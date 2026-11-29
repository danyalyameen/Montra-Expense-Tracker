import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';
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
    if (_ignore.hasMatch(lower) || _promo.hasMatch(lower)) return null;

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

  // Not payments: codes, marketing, failures, requests, reminders.
  static final RegExp _ignore = RegExp(
    r'\b(otp|one[- ]time|passcode|verification|verify|security code|'
    r'log ?in|sign ?in|password|declined|failed|unsuccessful|insufficient|'
    r'reversed|cancelled|canceled|requested|request from|requests|'
    r'offer|promo|cashback offer|earn up to|win|reward points|'
    r'due on|due date|statement is ready|minimum payment|reminder|'
    r'scheduled for|will be taken|upcoming)\b|%',
  );

  // Marketing: what could happen, not what did. Banks send these from the
  // same app as real payments ("Get £20 when you invite a friend").
  static final RegExp _promo = RegExp(
    r'\b(could|might|up to|earn|win|chance|refer|referral|invite|'
    r'friend|apply|eligible|pre-?approved|approved for|upgrade|premium|'
    r'subscribe|trial|free|deal|deals|exclusive|limited time|bonus|'
    r'reward|rewards|voucher|coupon|discount|sale|black friday|'
    r'cyber monday|loan|borrow|credit limit|limit increase|overdraft|'
    r'invest|investing|stocks|crypto|did you know|learn more|find out|'
    r'tap to|don.t miss|last chance|new feature|now available|introducing|'
    r'get paid early|switch|unlock|join|treat yourself|save money|'
    r'save up|start saving|when you|if you|for just|only|per month|'
    r'a month|/month|/mo\b|from just|starting at)\b'
    // German, French, Spanish, Italian, Dutch.
    r'|\b(gewinnen|angebot|rabatt|jetzt|gratis|kostenlos|offre|promo|'
    r'gagnez|remise|oferta|descuento|gana|offerta|sconto|vinci|'
    r'aanbieding|korting|winnen)\b',
    unicode: true,
  );

  static final RegExp _balanceWord = RegExp(
    r'(balance|bal\.?|available|avl\.?)\s*(is|of|now|:)?\s*$',
  );

  // Checked before the debit words: "paid you" and "sent you" are income.
  static final RegExp _credit = RegExp(
    r'\b(received|receive|deposit|deposited|credited|refund|refunded|'
    r'paid you|sent you|incoming|salary|money in|added to your|'
    r'top[- ]?up|topped up|you got|transfer from|from|'
    // German, French, Spanish, Italian, Dutch.
    r'gutschrift|eingang|erhalten|reçu|recu|recibido|recibida|ricevuto|'
    r'ricevuti|ontvangen|bijschrijving|virement reçu)\b',
    unicode: true,
  );

  static final RegExp _debit = RegExp(
    r'\b(spent|spend|paid|payment|purchase|purchased|debited|debit|'
    r'withdrawn|withdrawal|withdrew|charged|charge|sent|transfer to|'
    r'money out|direct debit|standing order|card|transaction|at|'
    r'zahlung|bezahlt|abbuchung|lastschrift|kartenzahlung|umsatz|'
    r'paiement|achat|débit|debit|pago|compra|cargo|pagamento|acquisto|'
    r'addebito|betaling|aankoop|afschrijving)\b',
    unicode: true,
  );

  static TransactionType? _direction(String lower, String body) {
    final credit = _credit.firstMatch(lower);
    final debit = _debit.firstMatch(lower);
    if (credit != null && debit != null) {
      // "paid you" / "sent you" always mean money in.
      if (RegExp(r'\b(paid you|sent you|refund)').hasMatch(lower)) {
        return TransactionType.income;
      }
      // Otherwise the stronger signal is the one that comes first.
      return credit.start < debit.start
          ? TransactionType.income
          : TransactionType.expense;
    }
    if (credit != null) return TransactionType.income;
    if (debit != null) return TransactionType.expense;
    // Some apps show only "Pret A Manger" and "£4.50": a body that is
    // nothing but the amount (and maybe an emoji) is a spend.
    final rest = body
        .replaceAll(RegExp(r'[£€$]|\b[A-Z]{3}\b|[\d.,\s]'), '')
        .replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    return rest.isEmpty ? TransactionType.expense : null;
  }

  static final RegExp _merchantAfter = RegExp(
    r"\b(?:at|to|from|with|an|bei|von|chez|à|en|presso|da|bij|van)\s+([A-Za-z0-9&'’.\- ]{2,40}?)"
    r'(?=\s+(?:on|using|via|for|with|card|ending|today|was|has|is)\b|'
    r'[.,!:;\n(]|\s*$)',
  );

  static String? _merchant(String body, TransactionType type) {
    for (final m in _merchantAfter.allMatches(body)) {
      final name = _clean(m.group(1)!);
      if (name == null) continue;
      final word = body.substring(m.start).split(' ').first.toLowerCase();
      // "from" names the payer of income; "to"/"at" the payee of a spend.
      final payer = _payerWords.contains(word);
      if (type == TransactionType.income && !payer) continue;
      if (type == TransactionType.expense && payer) continue;
      return name;
    }
    // "Anna sent you €20" / "Anna paid you £5": the payer comes first.
    if (type == TransactionType.income) {
      final m = RegExp(
        r"^([A-Za-z][A-Za-z'’.\- ]{1,30}?)\s+(?:sent|paid) you",
        caseSensitive: false,
      ).firstMatch(body.trim());
      if (m != null) return _clean(m.group(1)!);
    }
    return null;
  }

  static const Set<String> _payerWords = {'from', 'von', 'da', 'van'};

  static String? _titleAsMerchant(String title, String appName, _Amount a) {
    final t = title.trim();
    if (t.isEmpty || t.toLowerCase() == appName.trim().toLowerCase()) {
      return null;
    }
    // A title that is itself the amount or a generic heading says nothing.
    if (RegExp(r'\d').hasMatch(t)) return null;
    if (RegExp(
      r'^(payment|purchase|transaction|card|spent|money|notification|alert)',
      caseSensitive: false,
    ).hasMatch(t)) {
      return null;
    }
    return _clean(t);
  }

  static String? _clean(String raw) {
    var s = raw
        .replaceAll(RegExp(r'[^\p{L}\p{N}&\x27’.\- ]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    s = s.replaceAll(RegExp(r'[.\-]+$'), '').trim();
    if (s.length < 2) return null;
    const generic = {'your account', 'your card', 'you', 'account', 'card'};
    if (generic.contains(s.toLowerCase())) return null;
    return s;
  }

  // Amounts --------------------------------------------------------------

  static const Map<String, String> _symbols = {'£': 'GBP', '€': 'EUR'};
  static const Set<String> _dollarCurrencies = {
    'USD', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', //
  };
  static const Set<String> _dotDecimal = {
    'USD', 'GBP', 'CAD', 'AUD', 'NZD', 'SGD', 'HKD', 'MXN', 'CHF', 'JPY', //
    'INR', 'PKR', 'IEP',
  };
  static const Set<String> _kronaCurrencies = {'SEK', 'NOK', 'DKK', 'ISK'};

  static final RegExp _amountPattern = RegExp(
    r'(?<pre>[£€$]|\b[A-Z]{3}\b|\bkr\.?|\bzł)?\s?'
    r'(?<num>\d{1,3}(?:[,.\s’\x27]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)'
    r'(?!\d)\s?(?<post>[£€$]|\b[A-Z]{3}\b|kr\b|zł)?',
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
    if (m.toLowerCase() == 'kr') {
      return _kronaCurrencies.contains(wallet.code) ? wallet : _notCurrency;
    }
    if (m == 'zł') return Currency.tryParse('PLN') ?? _notCurrency;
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
