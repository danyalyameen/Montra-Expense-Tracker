import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_platform.dart';
import 'package:expense_tracker/features/autotrack/data/autotrack_store.dart';
import 'package:expense_tracker/features/autotrack/domain/ai_categorizer.dart';
import 'package:expense_tracker/features/autotrack/domain/autotrack.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

/// What a bank last said a wallet held, against what Tilly works out.
final class BalanceCheck extends Equatable {
  const BalanceCheck({
    required this.walletId,
    required this.reported,
    required this.computed,
    required this.at,
  });

  final String walletId;
  final Money reported;
  final Money computed;
  final DateTime at;

  bool get matches => reported == computed;
  Money get difference =>
      Money(reported.minorUnits - computed.minorUnits, reported.currency);

  @override
  List<Object?> get props => [walletId, reported, computed, at];
}

final class AutoTrackState extends Equatable {
  const AutoTrackState({
    this.supported = false,
    this.hasAccess = false,
    this.links = const {},
    this.review = const {},
    this.filled = const {},
    this.balances = const {},
    this.aiAvailable = false,
    this.aiEnabled = false,
  });

  /// This build can reach Gemini (through Tilly's server).
  final bool aiAvailable;

  /// The user allowed merchant names to be sent to Gemini.
  final bool aiEnabled;

  final bool supported;
  final bool hasAccess;

  /// Bank app package → wallet id.
  final Map<String, String> links;

  /// Auto-recorded transaction id → merchant key, waiting for a category.
  final Map<String, String> review;

  /// Auto-recorded transaction id → how its category was filled in
  /// (`learned:merchant` or `guessed:merchant`), until checked.
  final Map<String, String> filled;

  /// Wallet id → the last balance its bank reported.
  final Map<String, ({int minor, DateTime at})> balances;

  bool get active => supported && hasAccess && links.isNotEmpty;

  AutoTrackState copyWith({
    bool? supported,
    bool? hasAccess,
    Map<String, String>? links,
    Map<String, String>? review,
    Map<String, String>? filled,
    Map<String, ({int minor, DateTime at})>? balances,
    bool? aiAvailable,
    bool? aiEnabled,
  }) => AutoTrackState(
    supported: supported ?? this.supported,
    hasAccess: hasAccess ?? this.hasAccess,
    links: links ?? this.links,
    review: review ?? this.review,
    filled: filled ?? this.filled,
    balances: balances ?? this.balances,
    aiAvailable: aiAvailable ?? this.aiAvailable,
    aiEnabled: aiEnabled ?? this.aiEnabled,
  );

  @override
  List<Object?> get props => [
    supported,
    hasAccess,
    links,
    review,
    filled,
    balances,
    aiAvailable,
    aiEnabled,
  ];
}

/// Records payments from linked bank apps' notifications into their
/// wallets, learns each merchant's category, and keeps a list of the ones
/// still waiting for the user to pick a category.
class AutoTrackCubit extends Cubit<AutoTrackState> {
  AutoTrackCubit({
    required this._platform,
    required this._store,
    required this._ledger,
    this._ai = const NoAiCategorizer(),
  }) : super(const AutoTrackState()) {
    emit(
      _fromStore().copyWith(
        supported: _platform.isSupported,
        aiAvailable: _ai.available,
        aiEnabled: _ai.available && _store.aiEnabled,
      ),
    );
    _captured = _platform.captured.listen((_) => unawaited(process()));
  }

  final AutoTrackPlatform _platform;
  final AutoTrackStore _store;
  final LedgerRepository _ledger;
  final AiCategorizer _ai;
  late final StreamSubscription<void> _captured;
  Future<int>? _running;
  static const Uuid _uuid = Uuid();

  AutoTrackPlatform get platform => _platform;

  AutoTrackState _fromStore() {
    final balances = <String, ({int minor, DateTime at})>{};
    for (final e in _store.balances.entries) {
      final parts = e.value.split('@');
      final minor = int.tryParse(parts.first);
      final at = parts.length == 2 ? DateTime.tryParse(parts[1]) : null;
      if (minor != null && at != null) {
        balances[e.key] = (minor: minor, at: at);
      }
    }
    return state.copyWith(
      links: _store.links,
      review: _store.review,
      filled: _store.filled,
      balances: balances,
    );
  }

  /// At launch and whenever the app returns: checks access, then records
  /// anything captured meanwhile.
  Future<void> refresh() async {
    if (!_platform.isSupported) return;
    bool access;
    try {
      access = await _platform.hasAccess();
      await _platform.setWatched(state.links.keys.toSet());
    } on Object catch (error, stackTrace) {
      addError(error, stackTrace);
      return;
    }
    if (isClosed) return;
    emit(state.copyWith(hasAccess: access));
    await process();
  }

  /// Records captured payments. Returns how many were added. Overlapping
  /// calls share one run, and each notification maps to a fixed id, so a
  /// payment is never recorded twice.
  Future<int> process() =>
      _running ??= _process().whenComplete(() => _running = null);

  Future<int> _process() async {
    if (!_platform.isSupported) return 0;
    final captured = await _platform.take();
    if (captured.isEmpty) return 0;
    final planned = AutoTrackPlanner.plan(
      captured: captured,
      ledger: _ledger.current,
      links: state.links,
      rules: _store.rules,
      autoIds: _store.autoIds.toSet(),
    );
    final review = {...state.review};
    final filled = _pruned(state.filled);
    final balances = {...state.balances};
    for (final p in planned) {
      await _ledger.saveTransaction(p.transaction);
      final key = p.merchantKey ?? '';
      switch (p.filledBy) {
        case FilledBy.none:
          review[p.transaction.id] = key;
        case FilledBy.learned:
          filled[p.transaction.id] = 'learned:$key';
        case FilledBy.guessed:
          filled[p.transaction.id] = 'guessed:$key';
        case FilledBy.ai:
          filled[p.transaction.id] = 'ai:$key';
      }
      final reported = p.reportedBalance;
      if (reported != null) {
        final previous = balances[p.transaction.walletId];
        if (previous == null ||
            !previous.at.isAfter(p.transaction.occurredAt)) {
          balances[p.transaction.walletId] = (
            minor: reported.minorUnits,
            at: p.transaction.occurredAt,
          );
        }
      }
    }
    await _store.addAutoIds(planned.map((p) => p.transaction.id));
    await _store.saveReview(review);
    await _store.saveFilled(filled);
    await _store.saveBalances({
      for (final e in balances.entries)
        e.key: '${e.value.minor}@${e.value.at.toIso8601String()}',
    });
    if (!isClosed) {
      emit(state.copyWith(review: review, filled: filled, balances: balances));
    }
    await fillWithAi();
    return planned.length;
  }

  /// Lets Gemini choose categories, or stops it. Nothing is sent until on.
  Future<void> setAiEnabled({required bool enabled}) async {
    await _store.setAiEnabled(enabled: enabled);
    if (!isClosed) emit(state.copyWith(aiEnabled: enabled && _ai.available));
    if (enabled) await fillWithAi();
  }

  /// Sends the merchants of payments waiting under Needs category to
  /// Gemini (each name once) and moves those it places to Auto-filled,
  /// marked "AI". Does nothing unless the user turned it on. A failure
  /// (offline, daily limit) leaves them waiting.
  Future<void> fillWithAi() async {
    if (!state.aiEnabled || state.review.isEmpty) return;
    final ledger = _ledger.current;
    final byKey = <String, List<LedgerTransaction>>{};
    final items = <AiItem>[];
    for (final t in ledger.transactions) {
      final key = state.review[t.id];
      if (key == null) continue;
      final id = key.isEmpty ? t.id : key;
      final list = byKey.putIfAbsent(id, () => []);
      if (list.isEmpty && t.note.trim().isNotEmpty) {
        items.add(AiItem(id: id, text: t.note.trim(), type: t.type));
      }
      list.add(t);
    }
    if (items.isEmpty) return;
    Map<String, String> answer;
    try {
      answer = await _ai.categorize(items, ledger.categories);
    } on Object catch (error, stackTrace) {
      addError(error, stackTrace);
      return;
    }
    if (answer.isEmpty || isClosed) return;
    final review = {...state.review};
    final filled = {...state.filled};
    for (final MapEntry(key: id, value: categoryId) in answer.entries) {
      for (final t in byKey[id] ?? const <LedgerTransaction>[]) {
        if (!ledger.categories.any(
          (c) => c.id == categoryId && c.type == t.type,
        )) {
          continue;
        }
        await _ledger.saveTransaction(
          LedgerTransaction(
            id: t.id,
            type: t.type,
            amount: t.amount,
            walletId: t.walletId,
            toWalletId: t.toWalletId,
            categoryId: categoryId,
            note: t.note,
            occurredAt: t.occurredAt,
            receiptPath: t.receiptPath,
          ),
        );
        final key = review.remove(t.id) ?? '';
        filled[t.id] = 'ai:$key';
      }
    }
    await _store.saveReview(review);
    await _store.saveFilled(filled);
    if (!isClosed) emit(state.copyWith(review: review, filled: filled));
  }

  /// Saves imported statement lines and lists them for a check, like
  /// captured payments: learned and guessed ones under Auto-filled, the
  /// rest under Needs category.
  Future<void> addImported(List<AutoTracked> items) async {
    final review = {...state.review};
    final filled = {...state.filled};
    for (final p in items) {
      await _ledger.saveTransaction(p.transaction);
      final key = p.merchantKey ?? '';
      switch (p.filledBy) {
        case FilledBy.none:
          review[p.transaction.id] = key;
        case FilledBy.learned:
          filled[p.transaction.id] = 'learned:$key';
        case FilledBy.guessed:
          filled[p.transaction.id] = 'guessed:$key';
        case FilledBy.ai:
          filled[p.transaction.id] = 'ai:$key';
      }
    }
    await _store.saveReview(review);
    await _store.saveFilled(filled);
    if (!isClosed) emit(state.copyWith(review: review, filled: filled));
    await fillWithAi();
  }

  /// Learned merchant rules, for the import preview.
  Map<String, String> get rules => _store.rules;

  /// [filled] without payments that have since been deleted.
  Map<String, String> _pruned(Map<String, String> filled) {
    final live = {for (final t in _ledger.current.transactions) t.id};
    return {
      for (final e in filled.entries)
        if (live.contains(e.key)) e.key: e.value,
    };
  }

  static String _keyOf(String? filledValue) {
    if (filledValue == null) return '';
    final i = filledValue.indexOf(':');
    return i < 0 ? '' : filledValue.substring(i + 1);
  }

  /// The auto-filled category is right. A guess becomes a learned rule.
  Future<void> confirm(String transactionId) => confirmAll([transactionId]);

  Future<void> confirmAll([Iterable<String>? ids]) async {
    final filled = {...state.filled};
    final rules = {..._store.rules};
    for (final id in [...(ids ?? filled.keys)]) {
      final value = filled.remove(id);
      final t = _ledger.current.transactions
          .where((t) => t.id == id)
          .firstOrNull;
      final key = _keyOf(value);
      if (t?.categoryId != null && key.isNotEmpty) rules[key] = t!.categoryId!;
    }
    await _store.saveRules(rules);
    await _store.saveFilled(filled);
    if (!isClosed) emit(state.copyWith(filled: filled));
  }

  Future<void> openAccessSettings() => _platform.openAccessSettings();

  Future<List<InstalledApp>> installedApps() async {
    final apps = await _platform.installedApps();
    // Banks and payment apps first, then the rest by name.
    return [
      ...apps.where((a) => a.looksFinancial),
      ...apps.where((a) => !a.looksFinancial),
    ];
  }

  Future<void> link(String packageName, String walletId) =>
      _saveLinks({...state.links, packageName: walletId});

  Future<void> unlink(String packageName) =>
      _saveLinks({...state.links}..remove(packageName));

  Future<void> _saveLinks(Map<String, String> links) async {
    await _store.saveLinks(links);
    await _platform.setWatched(links.keys.toSet());
    if (!isClosed) emit(state.copyWith(links: links));
  }

  /// Sets the category (and note) of an auto-recorded payment and
  /// remembers the category for that merchant from now on.
  Future<void> categorize(
    String transactionId, {
    required String categoryId,
    String? note,
  }) async {
    final t = _ledger.current.transactions
        .where((t) => t.id == transactionId)
        .firstOrNull;
    final review = {...state.review};
    final filled = {...state.filled};
    final key =
        review.remove(transactionId) ?? _keyOf(filled.remove(transactionId));
    if (t != null) {
      await _ledger.saveTransaction(
        LedgerTransaction(
          id: t.id,
          type: t.type,
          amount: t.amount,
          walletId: t.walletId,
          toWalletId: t.toWalletId,
          categoryId: categoryId,
          note: note ?? t.note,
          occurredAt: t.occurredAt,
          receiptPath: t.receiptPath,
        ),
      );
      if (key.isNotEmpty) {
        await _store.saveRules({..._store.rules, key: categoryId});
      }
    }
    await _store.saveReview(review);
    await _store.saveFilled(filled);
    if (!isClosed) emit(state.copyWith(review: review, filled: filled));
  }

  /// Changes only the note of an auto-recorded payment.
  Future<void> setNote(String transactionId, String note) async {
    final t = _ledger.current.transactions
        .where((t) => t.id == transactionId)
        .firstOrNull;
    if (t == null) return;
    await _ledger.saveTransaction(
      LedgerTransaction(
        id: t.id,
        type: t.type,
        amount: t.amount,
        walletId: t.walletId,
        toWalletId: t.toWalletId,
        categoryId: t.categoryId,
        note: note,
        occurredAt: t.occurredAt,
        receiptPath: t.receiptPath,
      ),
    );
  }

  /// Keeps the payment as it is and takes it off the review list.
  Future<void> keep(String transactionId) async {
    final review = {...state.review}..remove(transactionId);
    final filled = {...state.filled}..remove(transactionId);
    await _store.saveReview(review);
    await _store.saveFilled(filled);
    if (!isClosed) emit(state.copyWith(review: review, filled: filled));
  }

  /// Not a real payment: deletes it.
  Future<void> discard(String transactionId) async {
    await _ledger.deleteTransaction(transactionId);
    await keep(transactionId);
  }

  /// Compares each wallet's last reported bank balance with Tilly's own
  /// balance at that moment.
  List<BalanceCheck> balanceChecks() {
    final ledger = _ledger.current;
    final checks = <BalanceCheck>[];
    for (final e in state.balances.entries) {
      final wallet = ledger.wallets.where((w) => w.id == e.key).firstOrNull;
      if (wallet == null) continue;
      checks.add(
        BalanceCheck(
          walletId: wallet.id,
          reported: Money(e.value.minor, wallet.openingBalance.currency),
          computed: balanceAt(ledger, wallet, e.value.at),
          at: e.value.at,
        ),
      );
    }
    return checks;
  }

  /// Adds one adjustment so the wallet matches what the bank reported.
  Future<void> matchBankBalance(BalanceCheck check) async {
    final diff = check.difference.minorUnits;
    if (diff == 0) return;
    final type = diff > 0 ? TransactionType.income : TransactionType.expense;
    final other = type == TransactionType.income
        ? 'other_income'
        : 'other_expense';
    await _ledger.saveTransaction(
      LedgerTransaction(
        id: _uuid.v4(),
        type: type,
        amount: Money(diff.abs(), check.reported.currency),
        walletId: check.walletId,
        categoryId: _ledger.current.categories.any((c) => c.id == other)
            ? other
            : null,
        note: 'Balance matched to bank',
        occurredAt: check.at,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _captured.cancel();
    return super.close();
  }
}

/// [wallet]'s balance counting only transactions up to [at].
Money balanceAt(LedgerSnapshot ledger, Wallet wallet, DateTime at) {
  final currency = wallet.openingBalance.currency;
  var total = wallet.openingBalance.minorUnits;
  for (final t in ledger.transactions) {
    if (t.occurredAt.isAfter(at) || t.amount.currency != currency) continue;
    final units = t.amount.minorUnits;
    if (t.walletId == wallet.id) {
      total += t.type == TransactionType.income ? units : -units;
    } else if (t.toWalletId == wallet.id) {
      total += units;
    }
  }
  return Money(total, currency);
}
