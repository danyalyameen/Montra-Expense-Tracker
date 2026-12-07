import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
import 'package:expense_tracker/features/autotrack/domain/bank_lexicon.dart';
import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';

/// A money movement read out of a bank or wallet app's notification.
final class ParsedPayment extends Equatable {
  const ParsedPayment({
    required this.type,
    required this.amount,
    this.merchant,
    this.balance,
  });

  /// Expense (money left the account) or income (money came in).
  final TransactionType type;
  final Money amount;

  /// Who was paid or who paid, when the notification says so.
  final String? merchant;

  /// The account balance after the payment, when the notification says so.
  final Money? balance;

  @override
  List<Object?> get props => [type, amount, merchant, balance];
}

/// Reads payments out of bank notifications, such as
/// "You spent £4.50 at Pret A Manger" or "Anna sent you €20.00".
///
/// It errs on the side of ignoring: one-time codes, offers, declined
/// payments and requests are never read as payments, and an amount in a
/// currency other than the wallet's is skipped rather than guessed at.
abstract final class PaymentParser {
  static ParsedPayment? parse({
    required String title,
    required String text,
    required Currency currency,
    String appName = '',
  }) {
    final body = text.trim().isEmpty ? title : text;
    final all = '$title\n$body';
    final lower = all.toLowerCase();
    if (_ignore(lower) || _promo(lower)) return null;

    final amounts = _amounts(all, currency);
    if (amounts.isEmpty) return null;

    // "Balance: £1,234.56" names the balance, not the payment.
    _Amount? balance;
    final payments = <_Amount>[];
    for (final a in amounts) {
      final before = lower.substring(0, a.start);
      final window = before.length > 30
          ? before.substring(before.length - 30)
          : before;
      if (_balanceWord.hasMatch(window)) {
        balance ??= a;
      } else {
        payments.add(a);
      }
    }
    if (payments.isEmpty) return null;
    final payment = payments.first;
    // Another currency (a purchase abroad) is not guessed at.
    if (payment.currency != null && payment.currency!.code != currency.code) {
      return null;
    }
    final minor = payment.minor;
    if (minor <= 0) return null;

    final type = _direction(lower, body);
    if (type == null) return null;

    final merchant =
        _merchant(body, type) ?? _titleAsMerchant(title, appName, payment);
    return ParsedPayment(
      type: type,
      amount: Money(minor, currency),
      merchant: merchant,
      balance:
          balance != null &&
              (balance.currency == null ||
                  balance.currency!.code == currency.code)
          ? Money(balance.minor, currency)
          : null,
    );
  }

  /// Whole words or phrases from [words], in any letter case and any
  /// alphabet ("płatność" is a word; "payment" in "payments" is not).
  static RegExp _words(List<String> words) {
    final sorted = [...words]..sort((a, b) => b.length.compareTo(a.length));
    return RegExp(
      '(?<![\\p{L}\\p{N}])(?:${sorted.map(RegExp.escape).join('|')})'
      '(?![\\p{L}\\p{N}])',
      unicode: true,
      caseSensitive: false,
    );
  }

  static String _alternation(List<String> words) => ([
    ...words,
  ]..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|');

  // Not payments: codes, failures, requests, reminders, percentages.
  static final RegExp _ignoreWords = _words(BankLexicon.ignore);
  static bool _ignore(String text) =>
      text.contains('%') || _ignoreWords.hasMatch(text);

  // Marketing: what could happen, not what did. Banks send these from the
  // same app as real payments ("Get £20 when you invite a friend").
  static final RegExp _promoWords = _words(BankLexicon.promo);
  static bool _promo(String text) =>
      _promoWords.hasMatch(text) || RegExp(r'/\s?mo(nth)?\b').hasMatch(text);

  // "Balance: £1,234.56", "Kontostand ist 12,00 €", "saldo: 85 zł".
  static final RegExp _balanceWord = RegExp(
    '(?<![\\p{L}])(?:${_alternation(BankLexicon.balance)})\\.?'
    '\\s*(?:\\p{L}{1,8}\\s*)?:?\\s*\$',
    unicode: true,
    caseSensitive: false,
  );

  static final RegExp _credit = _words(BankLexicon.credit);
  static final RegExp _strongCredit = _words(BankLexicon.strongCredit);
  static final RegExp _debit = _words(BankLexicon.debit);

  static TransactionType? _direction(String lower, String body) {
    final credit = _credit.firstMatch(lower);
    final debit = _debit.firstMatch(lower);
    if (credit != null && debit != null) {
      // "paid you" / "sent you" always mean money in.
      if (_strongCredit.hasMatch(lower)) return TransactionType.income;
      // Otherwise the stronger signal is the one that comes first.
      return credit.start < debit.start
          ? TransactionType.income
          : TransactionType.expense;
    }
    if (credit != null || _strongCredit.hasMatch(lower)) {
      return TransactionType.income;
    }
    if (debit != null) return TransactionType.expense;
    // Some apps show only "Pret A Manger" and "£4.50": a body that is
    // nothing but the amount (and maybe an emoji) is a spend.
    final rest = body
        .replaceAll(_amountPattern, '')
        .replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    return rest.isEmpty ? TransactionType.expense : null;
  }

  static final RegExp _merchantAfter = RegExp(
    '(?<![\\p{L}\\p{N}])'
    '(${_alternation([...BankLexicon.payeeBefore, ...BankLexicon.payerBefore])})'
    "\\s+([\\p{L}][\\p{L}\\p{N}&'’.\\- ]{1,39}?)"
    '(?=\\s+(?:${_alternation(BankLexicon.afterName)})(?![\\p{L}\\p{N}])|'
    '[.,!:;\\n(]|\\s*\$)',
    unicode: true,
    caseSensitive: false,
  );

  static final Set<String> _payerWords = BankLexicon.payerBefore.toSet();

  // "Anna sent you €20", "Anna hat dir 20 € gesendet": the payer first.
  static final RegExp _payerFirst = RegExp(
    "^([\\p{L}][\\p{L}'’.\\- ]{1,30}?)\\s+"
    '(?:${_alternation([
      'sent you', 'paid you', 'hat dir', "t'a envoyé", 'vous a envoyé', //
      'te ha enviado', 'te envió', 'ti ha inviato', 'heeft je', 'te enviou',
      'wysłał', 'wysłała', 'skickade', 'har sendt', 'sendte', 'lähetti',
      'ți-a trimis', 'vám poslal',
    ])})',
    unicode: true,
    caseSensitive: false,
  );

  static String? _merchant(String body, TransactionType type) {
    for (final m in _merchantAfter.allMatches(body)) {
      final name = _clean(m.group(2)!);
      if (name == null) continue;
      // "from" names the payer of income; "to"/"at" the payee of a spend.
      final payer = _payerWords.contains(m.group(1)!.toLowerCase());
      if (type == TransactionType.income && !payer) continue;
      if (type == TransactionType.expense && payer) continue;
      return name;
    }
    if (type == TransactionType.income) {
      final m = _payerFirst.firstMatch(body.trim());
      if (m != null) return _clean(m.group(1)!);
    }
    if (type == TransactionType.expense) {
      // "Your SNGPL bill of Rs. 1,850 has been paid".
      final m = _billOf.firstMatch(body);
      if (m != null) return _clean(m.group(1)!);
    }
    return null;
  }

  static final RegExp _billOf = RegExp(
    r'\byour\s+([\p{L}][\p{L}\p{N}&.\- ]{1,24}?)\s+bill\b',
    unicode: true,
    caseSensitive: false,
  );

  /// Phone, account and card numbers ("03451234567", "****1234",
  /// "03XX-XXXX567") are not part of a name, and must not leave the phone
  /// with it (merchant names go to Smart categories).
  static bool _isNumberLike(String token) {
    final digits = RegExp(r'\d').allMatches(token).length;
    final masked = RegExp(r'[*•]|[xX]{2,}').hasMatch(token);
    // Store numbers ("TESCO 2041") are short and stay.
    return digits >= 6 || (masked && token.length >= 4);
  }

  static final RegExp _genericTitle = RegExp(
    '^(?:${_alternation(BankLexicon.genericTitles)})',
    unicode: true,
    caseSensitive: false,
  );

  static String? _titleAsMerchant(String title, String appName, _Amount a) {
    final t = title.trim();
    if (t.isEmpty || t.toLowerCase() == appName.trim().toLowerCase()) {
      return null;
    }
    // A title that is itself the amount or a generic heading says nothing.
    if (RegExp(r'\d').hasMatch(t) || _genericTitle.hasMatch(t)) return null;
    return _clean(t);
  }

  static String? _clean(String raw) {
    var s = raw
        .replaceAll(RegExp(r'[^\p{L}\p{N}&\x27’.\- ]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    s = s
        .split(' ')
        .where((t) => !_isNumberLike(t))
        .join(' ')
        .replaceAll(RegExp(r'[.\-]+$'), '')
        .trim();
    if (s.length < 2) return null;
    const generic = {'your account', 'your card', 'you', 'account', 'card'};
    if (generic.contains(s.toLowerCase())) return null;
    return s;
  }

  // Amounts --------------------------------------------------------------

  static const Map<String, String> _symbols = {
    '£': 'GBP', '€': 'EUR', 'zł': 'PLN', 'Kč': 'CZK', 'lei': 'RON', //
    'Lei': 'RON', 'Ft': 'HUF',
  };
  static const Set<String> _dollarCurrencies = {
    'USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', //
  };
  static const Set<String> _dotDecimal = {
    'USD', 'GBP', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', 'CHF', 'JPY', //
    'INR', 'PKR', 'IEP',
  };
  static const Set<String> _kronaCurrencies = {'SEK', 'NOK', 'DKK', 'ISK'};

  /// "Rs" is the rupee in Pakistan, India, Sri Lanka and Nepal.
  static const Set<String> _rupeeCurrencies = {'PKR', 'INR', 'LKR', 'NPR'};

  static final RegExp _amountPattern = RegExp(
    r'(?<pre>[£€$₨₹]|\b[A-Z]{3}\b|\bkr\.?|\b[Rr][Ss]\.?|\bRe\.?|zł|Kč|'
    r'\blei\b|\bLei\b|\bFt\b)?\s?'
    r'(?<num>\d{1,3}(?:[,.\s’\x27]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)'
    r'(?!\d)\s?(?<post>[£€$]|\b[A-Z]{3}\b|kr\b\.?|zł|Kč|lei\b|Lei\b|Ft\b)?',
  );

  static List<_Amount> _amounts(String text, Currency wallet) {
    final out = <_Amount>[];
    for (final m in _amountPattern.allMatches(text)) {
      // A bare number ("card ending 1234") is not an amount; neither is
      // one next to a word that only looks like a code ("REF 1234").
      final options = [m.namedGroup('pre'), m.namedGroup('post')]
          .whereType<String>()
          .map((marker) => _currencyOf(marker, wallet))
          .where((c) => c != _notCurrency)
          .toList();
      if (options.isEmpty) continue;
      final currency = options.first;
      final minor = _toMinor(m.namedGroup('num')!, currency ?? wallet);
      if (minor == null) continue;
      out.add(_Amount(m.start, minor, currency));
    }
    return out;
  }

  static const Currency _notCurrency = Currency('XXX', decimalDigits: 0);

  /// The currency [marker] stands for; null when it is the wallet's own
  /// symbol in a form that could be several currencies ($, kr).
  static Currency? _currencyOf(String marker, Currency wallet) {
    final m = marker.trim().replaceAll('.', '');
    if (m == r'$') {
      return _dollarCurrencies.contains(wallet.code) ? wallet : Currency.usd;
    }
    if (m.toLowerCase() == 'rs' || m == 'Re' || m == '₨') {
      return _rupeeCurrencies.contains(wallet.code) ? wallet : Currency.pkr;
    }
    if (m == '₹') return Currency.tryParse('INR');
    if (m.toLowerCase() == 'kr') {
      return _kronaCurrencies.contains(wallet.code) ? wallet : _notCurrency;
    }
    final code = _symbols[m] ?? m;
    return Currency.tryParse(code) ?? _notCurrency;
  }

  /// "1,234.56", "1.234,56", "1 234,56", "4.50", "4,50", "12" → minor units.
  static int? _toMinor(String raw, Currency currency) {
    var s = raw.replaceAll(RegExp(r'[\s’\x27]'), '');
    final lastDot = s.lastIndexOf('.');
    final lastComma = s.lastIndexOf(',');
    final lastSep = lastDot > lastComma ? lastDot : lastComma;
    String whole;
    var fraction = '';
    if (lastSep == -1) {
      whole = s;
    } else {
      final after = s.length - lastSep - 1;
      final onlyOne = lastDot == -1 || lastComma == -1;
      // "1,250" is always 1250. "1.250" is 1250 only where the dot is not
      // the decimal point (EUR); for GBP or USD it has too many decimals.
      final grouping =
          s[lastSep] == ',' || !_dotDecimal.contains(currency.code);
      if (after == 3 && onlyOne && grouping) {
        // "1,250" or "1.250": a thousands separator, no fraction.
        whole = s.replaceAll(RegExp('[.,]'), '');
      } else {
        whole = s.substring(0, lastSep).replaceAll(RegExp('[.,]'), '');
        fraction = s.substring(lastSep + 1);
      }
    }
    s = fraction.isEmpty ? whole : '$whole.$fraction';
    if (fraction.length > currency.decimalDigits) return null;
    return Money.tryParse(s, currency)?.minorUnits;
  }
}

final class _Amount {
  const _Amount(this.start, this.minor, this.currency);
  final int start;
  final int minor;
  final Currency? currency;
}
