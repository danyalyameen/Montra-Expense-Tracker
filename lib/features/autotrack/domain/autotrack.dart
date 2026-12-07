import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/autotrack/domain/category_guesser.dart';
import 'package:expense_tracker/features/autotrack/domain/payment_parser.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:uuid/uuid.dart';

/// A notification from a linked bank app, as the phone captured it.
final class CapturedNotification extends Equatable {
  const CapturedNotification({
    required this.key,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.text,
    required this.postedAt,
    this.category = '',
    this.channel = '',
  });

  /// Android's notification category ("promo", "status", ...) and channel
  /// id ("marketing", "transactions", ...), as the bank app set them.
  final String category;
  final String channel;

  /// The bank app itself marked it as marketing.
  bool get isMarketing =>
      category == 'promo' ||
      category == 'recommendation' ||
      RegExp(
        r'market|promo|offer|deal|news|campaign|advert|recommend',
        caseSensitive: false,
      ).hasMatch(channel);

  /// Unique per notification; the same notification always has the same key.
  final String key;
  final String packageName;
  final String appName;
  final String title;
  final String text;
  final DateTime postedAt;

  @override
  List<Object?> get props => [key, packageName, title, text, postedAt];
}

/// An app on the phone the user can link to a wallet.
final class InstalledApp extends Equatable {
  const InstalledApp({
    required this.packageName,
    required this.name,
    this.icon,
  });

  final String packageName;
  final String name;

  /// PNG bytes of the app's icon.
  final List<int>? icon;

  /// Banks, cards and payment apps, so they can be listed first.
  bool get looksFinancial =>
      knownFinanceApps.contains(packageName) ||
      RegExp(
        r'bank|pay|paisa|wallet|money|cash|card|finance|credit|revolut|monzo|'
        r'wise|n26|bunq|chase|barclays|hsbc|lloyds|natwest|santander|ing\b',
        caseSensitive: false,
      ).hasMatch('$name $packageName');

  @override
  List<Object?> get props => [packageName, name];
}

/// Popular US, UK, EU and Pakistani banking and payment apps.
const Set<String> knownFinanceApps = {
  'co.uk.getmondo', // Monzo
  'com.revolut.revolut',
  'com.starlingbank.android',
  'com.transferwise.android', // Wise
  'de.number26.android', // N26
  'com.bunq.android',
  'com.paypal.android.p2pmobile',
  'com.squareup.cash', // Cash App
  'com.venmo',
  'com.chase.sig.android',
  'com.infonow.bofa', // Bank of America
  'com.wf.wellsfargomobile',
  'com.konylabs.capitalone',
  'com.barclays.android.barclaysmobilebanking',
  'uk.co.hsbc.hsbcukmobilebanking',
  'com.grppl.android.shell.CMBlloydsTSB73', // Lloyds
  'com.rbs.mobile.android.natwest',
  'uk.co.santander.santanderUK',
  'com.google.android.apps.walletnfcrel', // Google Wallet
  // Pakistan
  'pk.com.telenor.phoenix', // Easypaisa
  'com.techlogix.mobilinkcustomer', // JazzCash
};

/// How an auto-recorded payment got its category.
enum FilledBy {
  /// The user picked it for this merchant before.
  learned,

  /// Tilly guessed it from the merchant's name.
  guessed,

  /// Gemini chose it (only when the user allowed it).
  ai,

  /// Nothing to go on: the user should pick one.
  none,
}

/// One payment worked out from a notification, ready to save.
final class AutoTracked extends Equatable {
  const AutoTracked({
    required this.transaction,
    required this.merchantKey,
    required this.filledBy,
    this.reportedBalance,
  });

  final LedgerTransaction transaction;

  /// The balance the bank showed after this payment, if it showed one.
  final Money? reportedBalance;

  /// The merchant, normalised, so a category chosen once applies next time.
  final String? merchantKey;

  final FilledBy filledBy;

  /// No category to go on: the user should pick one.
  bool get needsReview => filledBy == FilledBy.none;

  @override
  List<Object?> get props => [
    transaction,
    merchantKey,
    filledBy,
    reportedBalance,
  ];
}

/// Turns captured notifications into transactions for the linked wallets.
abstract final class AutoTrackPlanner {
  static const Uuid _uuid = Uuid();

  /// How close in time a manual entry must be to count as the same payment.
  static const Duration sameWindow = Duration(hours: 3);

  /// The same for a recurring payment Tilly recorded on its due date.
  static const Duration recurringWindow = Duration(days: 2);

  /// [links]: bank app package → wallet id. [rules]: merchant key →
  /// category id. [autoIds]: transactions made by earlier runs.
  static List<AutoTracked> plan({
    required Iterable<CapturedNotification> captured,
    required LedgerSnapshot ledger,
    required Map<String, String> links,
    required Map<String, String> rules,
    required Set<String> autoIds,
  }) {
    // Subscriptions and salary Tilly records on their due date; the bank's
    // notice can come a day or two either side.
    final recurringNotes = {for (final r in ledger.recurring) r.name};
    final out = <AutoTracked>[];
    final taken = <String>{};
    final sorted = [...captured]
      ..sort((a, b) => a.postedAt.compareTo(b.postedAt));
    for (final n in sorted) {
      final walletId = links[n.packageName];
      if (walletId == null || n.isMarketing) continue;
      final wallet = ledger.wallets.where((w) => w.id == walletId).firstOrNull;
      if (wallet == null) continue;
      final parsed = PaymentParser.parse(
        title: n.title,
        text: n.text,
        currency: wallet.openingBalance.currency,
        appName: n.appName,
      );
      if (parsed == null) continue;

      final id = _uuid.v5(Namespace.url.value, 'tilly-autotrack:${n.key}');
      if (ledger.transactions.any((t) => t.id == id)) continue;

      // Already entered by hand: same wallet, type and amount, close in time.
      final manual = ledger.transactions.where(
        (t) =>
            !autoIds.contains(t.id) &&
            !taken.contains(t.id) &&
            t.walletId == walletId &&
            t.type == parsed.type &&
            t.amount == parsed.amount &&
            t.occurredAt.difference(n.postedAt).abs() <=
                (recurringNotes.contains(t.note)
                    ? recurringWindow
                    : sameWindow),
      );
      if (manual.isNotEmpty) {
        taken.add(manual.first.id);
        continue;
      }

      final key = merchantKey(parsed.merchant);
      bool usable(String? id) =>
          id != null &&
          ledger.categories.any((c) => c.id == id && c.type == parsed.type);
      final learned = key == null ? null : rules[key];
      final guessed = CategoryGuesser.guess(
        type: parsed.type,
        merchant: parsed.merchant,
        text: '${n.title} ${n.text}',
      );
      final (category, filledBy) = usable(learned)
          ? (learned, FilledBy.learned)
          : usable(guessed)
          ? (guessed, FilledBy.guessed)
          : (_fallback(ledger, parsed.type), FilledBy.none);
      out.add(
        AutoTracked(
          transaction: LedgerTransaction(
            id: id,
            type: parsed.type,
            amount: parsed.amount,
            walletId: walletId,
            categoryId: category,
            note: parsed.merchant ?? n.appName,
            occurredAt: n.postedAt,
          ),
          merchantKey: key,
          filledBy: filledBy,
          reportedBalance: parsed.balance,
        ),
      );
    }
    return out;
  }

  static String? _fallback(LedgerSnapshot ledger, TransactionType type) {
    final id = type == TransactionType.income
        ? 'other_income'
        : 'other_expense';
    if (ledger.categories.any((c) => c.id == id)) return id;
    return ledger.categories.where((c) => c.type == type).firstOrNull?.id;
  }

  /// "TESCO STORES 2041" and "Tesco Stores 3310" → "tesco stores".
  static String? merchantKey(String? merchant) {
    if (merchant == null) return null;
    final key = merchant
        .toLowerCase()
        .replaceAll(RegExp(r'[0-9#*]+'), ' ')
        .replaceAll(RegExp(r'[^\p{L} ]', unicode: true), ' ')
        .replaceAll(RegExp(r'\b(ltd|limited|inc|llc|plc|gmbh|sa|bv|co)\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return key.length < 2 ? null : key;
  }
}
