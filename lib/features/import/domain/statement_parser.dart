import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/core/money/money.dart';

/// One line of a bank statement.
final class StatementRow extends Equatable {
  const StatementRow({
    required this.date,
    required this.minor,
    required this.description,
    this.category = '',
    this.reference = '',
  });

  final DateTime date;

  /// Signed: negative is money out.
  final int minor;
  final String description;

  /// The bank's own category, when the file has one ("Groceries").
  final String category;

  /// The bank's id for the line (OFX FITID), when there is one.
  final String reference;

  StatementRow flipped() => StatementRow(
    date: date,
    minor: -minor,
    description: description,
    category: category,
    reference: reference,
  );

  @override
  List<Object?> get props => [date, minor, description, category, reference];
}

final class Statement extends Equatable {
  const Statement({
    required this.format,
    required this.rows,
    this.otherCurrency = 0,
    this.unreadable = 0,
  });

  /// "CSV", "OFX" or "QIF".
  final String format;
  final List<StatementRow> rows;

  /// Lines in another currency than the wallet's, left out.
  final int otherCurrency;

  /// Lines without a readable date or amount, left out.
  final int unreadable;

  @override
  List<Object?> get props => [format, rows, otherCurrency, unreadable];
}

final class StatementFormatException implements Exception {
  const StatementFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads the statements banks let you download: CSV (any delimiter, header
/// names in the main US, UK and EU languages), OFX/QFX and QIF.
abstract final class StatementParser {
  static Statement parse(String text, Currency currency) {
    final t = text.replaceFirst('﻿', '');
    if (t.contains('<OFX>') || t.contains('<STMTTRN>')) {
      return _ofx(t, currency);
    }
    if (RegExp(r'^\s*!Type:', multiLine: true).hasMatch(t)) {
      return _qif(t, currency);
    }
    return _csv(t, currency);
  }

  // CSV ------------------------------------------------------------------

  static const _dateWords = [
    'date',
    'posted',
    'datum',
    'buchungstag',
    'valuta',
    'fecha',
    'data',
    'päivämäärä',
    'dată',
    'data operazione',
    'transactiedatum',
    'dato',
    'buchung',
    'wertstellung',
  ];
  static const _payeeWords = [
    'merchant',
    'payee',
    'name',
    'counterparty',
    'beneficiary',
    'empfänger',
    'auftraggeber',
    'zahlungsempfänger',
    'begünstigter',
    'bénéficiaire',
    'beneficiario',
    'naam',
    'tegenpartij',
    'mottagare',
    'saaja',
    'beneficiar',
    'kontrahent',
    'odbiorca',
  ];
  static const _descriptionWords = [
    'description',
    'details',
    'memo',
    'narrative',
    'reference',
    'transaction',
    'verwendungszweck',
    'buchungstext',
    'beschreibung',
    'libellé',
    'libelle',
    'concepto',
    'descripción',
    'descripcion',
    'descrizione',
    'causale',
    'omschrijving',
    'mededelingen',
    'opis',
    'tytuł',
    'beskrivning',
    'tekst',
    'text',
    'kuvaus',
    'descriere',
    'detalii',
    'popis',
    'zpráva',
  ];
  static const _amountWords = [
    'amount',
    'value',
    'betrag',
    'umsatz',
    'montant',
    'importe',
    'importo',
    'bedrag',
    'kwota',
    'belopp',
    'beløb',
    'beløp',
    'summa',
    'määrä',
    'sumă',
    'suma',
    'částka',
    'valor',
    'montante',
  ];
  static const _debitWords = [
    'debit',
    'paid out',
    'money out',
    'withdrawal',
    'withdrawals',
    'out',
    'soll',
    'ausgang',
    'débit',
    'debit amount',
    'cargo',
    'cargos',
    'adeudo',
    'addebiti',
    'uscite',
    'af',
    'uitgaven',
    'obciążenia',
    'uttag',
    'ud',
    'ut',
    'débito',
  ];
  static const _creditWords = [
    'credit',
    'paid in',
    'money in',
    'deposit',
    'deposits',
    'in',
    'haben',
    'eingang',
    'crédit',
    'credit amount',
    'abono',
    'abonos',
    'accrediti',
    'entrate',
    'bij',
    'inkomsten',
    'wpływy',
    'insättning',
    'ind',
    'inn',
    'crédito',
  ];
  static const _currencyWords = [
    'currency',
    'währung',
    'devise',
    'moneda',
    'waluta',
    'měna',
    'moeda',
  ];
  static const _categoryWords = [
    'category',
    'kategorie',
    'catégorie',
    'categoría',
    'categoria',
    'categorie',
    'kategoria',
    'kategori',
  ];

  /// Columns that are never the date, amount or payee, matched as words
  /// ("Transaction Type", "Account Number", "Sort Code").
  static final RegExp _ignoredColumn = RegExp(
    r'(?<![\p{L}])(balance|saldo|solde|kontostand|fee|fees|gebühr|state|'
    r'status|time|type|typ|id|number|nummer|iban|bic|account|konto|code|'
    r'local|original|exchange|rate)(?![\p{L}])',
    unicode: true,
  );

  static Statement _csv(String text, Currency currency) {
    final lines = text
        .split(RegExp(r'\r\n|\n|\r'))
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      throw const StatementFormatException('The file is empty.');
    }
    final delimiter = _delimiter(lines.take(20).toList());
    final table = [for (final l in lines) _split(l, delimiter)];

    // The header: the first of the first 20 rows naming a date and money.
    int? headerAt;
    _Columns? cols;
    for (var i = 0; i < table.length && i < 20; i++) {
      final c = _columns(table[i]);
      if (c != null) {
        headerAt = i;
        cols = c;
        break;
      }
    }
    if (headerAt == null || cols == null) {
      throw const StatementFormatException(
        'Could not find the date and amount columns. Download the statement '
        'as CSV, OFX or QIF from your bank and try again.',
      );
    }

    final body = table.sublist(headerAt + 1);
    final order = _dateOrder([
      for (final r in body)
        if (cols.date < r.length) r[cols.date],
    ], currency);
    final rows = <StatementRow>[];
    var other = 0;
    var bad = 0;
    for (final r in body) {
      String cell(int? i) => i == null || i >= r.length ? '' : r[i].trim();
      final date = _date(cell(cols.date), order);
      final rowCurrency = cell(cols.currency).toUpperCase();
      if (rowCurrency.length == 3 && rowCurrency != currency.code) {
        other++;
        continue;
      }
      int? minor;
      if (cols.amount != null) {
        minor = _money(cell(cols.amount), currency);
      } else {
        final out = _money(cell(cols.debit), currency);
        final inn = _money(cell(cols.credit), currency);
        if (out != null && out != 0) {
          minor = -out.abs();
        } else if (inn != null) {
          minor = inn.abs();
        }
      }
      if (date == null || minor == null || minor == 0) {
        bad++;
        continue;
      }
      final payee = cell(cols.payee);
      final description = cell(cols.description);
      rows.add(
        StatementRow(
          date: date,
          minor: minor,
          description: _tidy(payee.isNotEmpty ? payee : description),
          category: cell(cols.category),
        ),
      );
    }
    return Statement(
      format: 'CSV',
      rows: rows,
      otherCurrency: other,
      unreadable: bad,
    );
  }

  static String _delimiter(List<String> lines) {
    var best = ',';
    var bestScore = -1;
    for (final d in [',', ';', '\t', '|']) {
      final counts = [for (final l in lines) _split(l, d).length];
      final common = counts.where((c) => c > 2).length;
      final score =
          common * 100 +
          (counts.isEmpty ? 0 : counts.reduce((a, b) => a > b ? a : b));
      if (common > 0 && score > bestScore) {
        best = d;
        bestScore = score;
      }
    }
    return best;
  }

  static List<String> _split(String line, String d) {
    final out = <String>[];
    final b = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        if (quoted && i + 1 < line.length && line[i + 1] == '"') {
          b.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (c == d && !quoted) {
        out.add(b.toString());
        b.clear();
      } else {
        b.write(c);
      }
    }
    out.add(b.toString());
    return out;
  }

  static bool _matches(
    String header,
    List<String> words, {
    bool exact = false,
  }) {
    for (final w in words) {
      if (header == w) return true;
      if (exact || w.length <= 3) continue;
      if (RegExp(
        '(?<![\\p{L}])${RegExp.escape(w)}(?![\\p{L}])',
        unicode: true,
      ).hasMatch(header)) {
        return true;
      }
    }
    return false;
  }

  static _Columns? _columns(List<String> row) {
    int? date, amount, debit, credit, payee, description, cur, category;
    for (var i = 0; i < row.length; i++) {
      final h = row[i].trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
      if (h.isEmpty) continue;
      if (_matches(h, _currencyWords, exact: true)) {
        cur ??= i;
      } else if (_matches(h, _dateWords)) {
        date ??= i;
      } else if (_ignoredColumn.hasMatch(h)) {
        continue;
      } else if (_matches(h, _categoryWords)) {
        category ??= i;
      } else if (_matches(h, _debitWords)) {
        debit ??= i;
      } else if (_matches(h, _creditWords)) {
        credit ??= i;
      } else if (_matches(h, _amountWords)) {
        amount ??= i;
      } else if (_matches(h, _payeeWords)) {
        payee ??= i;
      } else if (_matches(h, _descriptionWords)) {
        description ??= i;
      }
    }
    if (date == null) return null;
    if (amount == null && (debit == null || credit == null)) return null;
    return _Columns(
      date: date,
      amount: amount,
      debit: amount == null ? debit : null,
      credit: amount == null ? credit : null,
      payee: payee,
      description: description,
      currency: cur,
      category: category,
    );
  }

  /// "Monzo | Pret A Manger  " → "Pret A Manger"-ish: trims spaces and
  /// card-number noise.
  static String _tidy(String s) => s
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\b(CARD|POS|VIS|DD|SO|BGC|FPI|FPO)\b\s*'), '')
      .replaceAll(RegExp(r'\b\d{4,}\b'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // Dates ------------------------------------------------------------------

  /// Reads one date; [dayFirst] settles 05/11 (Europe) against 11/05 (US).
  static DateTime? parseDate(String s, {required bool dayFirst}) =>
      _date(s, dayFirst);

  /// Signed minor units from "-12.50", "(12.50)", "1.234,56", "12.50 DR".
  static int? parseMoney(String s, Currency currency) => _money(s, currency);

  /// Whether dates in [cells] put the day first.
  static bool dayFirst(List<String> cells, Currency currency) =>
      _dateOrder(cells, currency);

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, 'jul': 7,
    'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12, //
    'mär': 3, 'mai': 5, 'okt': 10, 'dez': 12, 'janv': 1, 'févr': 2,
    'fév': 2, 'avr': 4, 'juin': 6, 'juil': 7, 'août': 8, 'déc': 12,
    'ene': 1, 'abr': 4, 'ago': 8, 'dic': 12, 'gen': 1, 'mag': 5, 'giu': 6,
    'lug': 7, 'set': 9, 'ott': 10, 'mrt': 3, 'mei': 5,
  };

  /// true: day before month (Europe); false: month first (US).
  static bool _dateOrder(List<String> cells, Currency currency) {
    for (final c in cells) {
      final m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-]\d{2,4}')
          .firstMatch(c.trim());
      if (m == null) continue;
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2)!);
      if (a > 12) return true;
      if (b > 12) return false;
    }
    return currency.code != 'USD';
  }

  static DateTime? _date(String s, bool dayFirst) {
    final t = s.trim();
    if (t.isEmpty) return null;
    var m = RegExp(
      r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[T ](\d{1,2}):(\d{2}))?',
    ).firstMatch(t);
    if (m != null) {
      return _make(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
        m.group(4),
        m.group(5),
      );
    }
    m = RegExp(
      r'^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})(?:,?\s+(\d{1,2}):(\d{2}))?',
    ).firstMatch(t);
    if (m != null) {
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2)!);
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      return dayFirst
          ? _make(y, b, a, m.group(4), m.group(5))
          : _make(y, a, b, m.group(4), m.group(5));
    }
    // "05 Nov 2026", "5 Nov 26", "Nov 5, 2026"
    m = RegExp(
      r'^(\d{1,2})\.?\s+([A-Za-zÀ-ÿ]{3,5})\.?\s+(\d{2,4})',
      unicode: true,
    ).firstMatch(t);
    if (m != null) {
      final month =
          _months[m.group(2)!.toLowerCase().substring(0, 3)] ??
          _months[m.group(2)!.toLowerCase()];
      if (month == null) return null;
      var y = int.parse(m.group(3)!);
      if (y < 100) y += 2000;
      return _make(y, month, int.parse(m.group(1)!), null, null);
    }
    m = RegExp(r'^([A-Za-z]{3,9})\.?\s+(\d{1,2}),?\s+(\d{4})').firstMatch(t);
    if (m != null) {
      final month = _months[m.group(1)!.toLowerCase().substring(0, 3)];
      if (month == null) return null;
      return _make(
        int.parse(m.group(3)!),
        month,
        int.parse(m.group(2)!),
        null,
        null,
      );
    }
    return null;
  }

  static DateTime? _make(int y, int mo, int d, String? h, String? mi) {
    if (mo < 1 || mo > 12 || d < 1 || d > 31 || y < 1990 || y > 2100) {
      return null;
    }
    final date = DateTime(
      y,
      mo,
      d,
      h == null ? 12 : int.parse(h),
      mi == null ? 0 : int.parse(mi),
    );
    // 31 February rolls over: not a real date.
    return date.month == mo ? date : null;
  }

  // Money ------------------------------------------------------------------

  /// "-12.50", "(12.50)", "12.50-", "−1.234,56 €", "£12.50 DR" → signed minor.
  static int? _money(String raw, Currency currency) {
    var s = raw.trim();
    if (s.isEmpty) return null;
    var negative = false;
    final upper = s.toUpperCase();
    if (upper.endsWith(' DR') || upper.endsWith('DR')) {
      negative = true;
      s = s.substring(0, s.length - 2);
    } else if (upper.endsWith(' CR') || upper.endsWith('CR')) {
      s = s.substring(0, s.length - 2);
    }
    s = s.replaceAll('−', '-');
    if (s.startsWith('(') && s.endsWith(')')) {
      negative = true;
      s = s.substring(1, s.length - 1);
    }
    s = s.replaceAll(RegExp(r'[^\d,.\-+]'), '');
    if (s.startsWith('-')) {
      negative = !negative;
      s = s.substring(1);
    } else if (s.endsWith('-')) {
      negative = !negative;
      s = s.substring(0, s.length - 1);
    }
    s = s.replaceAll('+', '');
    if (s.isEmpty) return null;
    final lastDot = s.lastIndexOf('.');
    final lastComma = s.lastIndexOf(',');
    final lastSep = lastDot > lastComma ? lastDot : lastComma;
    var whole = s;
    var fraction = '';
    if (lastSep >= 0) {
      final after = s.length - lastSep - 1;
      if (after == 3 &&
          (lastDot == -1 || lastComma == -1) &&
          currency.decimalDigits != 3) {
        whole = s.replaceAll(RegExp('[.,]'), '');
      } else {
        whole = s.substring(0, lastSep).replaceAll(RegExp('[.,]'), '');
        fraction = s.substring(lastSep + 1);
      }
    }
    if (fraction.length > currency.decimalDigits) return null;
    final m = Money.tryParse(
      fraction.isEmpty ? whole : '$whole.$fraction',
      currency,
    );
    if (m == null) return null;
    return negative ? -m.minorUnits : m.minorUnits;
  }

  // OFX / QFX --------------------------------------------------------------

  static Statement _ofx(String text, Currency currency) {
    String? field(String block, String tag) {
      final m = RegExp(
        '<$tag>([^<\\r\\n]*)',
        caseSensitive: false,
      ).firstMatch(block);
      final v = m?.group(1)?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    final fileCurrency = field(text, 'CURDEF');
    if (fileCurrency != null && fileCurrency.toUpperCase() != currency.code) {
      final count = RegExp(
        '<STMTTRN>',
        caseSensitive: false,
      ).allMatches(text).length;
      return Statement(format: 'OFX', rows: const [], otherCurrency: count);
    }
    final rows = <StatementRow>[];
    var bad = 0;
    final blocks = text
        .split(RegExp('<STMTTRN>', caseSensitive: false))
        .skip(1);
    for (final b in blocks) {
      final posted = field(b, 'DTPOSTED');
      final amount = field(b, 'TRNAMT');
      final date = posted == null || posted.length < 8
          ? null
          : _make(
              int.parse(posted.substring(0, 4)),
              int.parse(posted.substring(4, 6)),
              int.parse(posted.substring(6, 8)),
              posted.length >= 12 ? posted.substring(8, 10) : null,
              posted.length >= 12 ? posted.substring(10, 12) : null,
            );
      final minor = amount == null ? null : _money(amount, currency);
      if (date == null || minor == null || minor == 0) {
        bad++;
        continue;
      }
      rows.add(
        StatementRow(
          date: date,
          minor: minor,
          description: _tidy(field(b, 'NAME') ?? field(b, 'MEMO') ?? ''),
          reference: field(b, 'FITID') ?? '',
        ),
      );
    }
    return Statement(format: 'OFX', rows: rows, unreadable: bad);
  }

  // QIF --------------------------------------------------------------------

  static Statement _qif(String text, Currency currency) {
    final rows = <StatementRow>[];
    var bad = 0;
    final records = text.split(RegExp(r'^\^\s*$', multiLine: true));
    final dates = <String>[];
    for (final r in records) {
      final d = RegExp(r'^D(.+)$', multiLine: true).firstMatch(r)?.group(1);
      if (d != null) dates.add(d.replaceAll("'", '/'));
    }
    final dayFirst = _dateOrder(dates, currency);
    for (final r in records) {
      final d = RegExp(r'^D(.+)$', multiLine: true).firstMatch(r)?.group(1);
      final t = RegExp(r'^[TU](.+)$', multiLine: true).firstMatch(r)?.group(1);
      if (d == null && t == null) continue;
      final date = d == null
          ? null
          : _date(d.trim().replaceAll("'", '/'), dayFirst);
      final minor = t == null ? null : _money(t, currency);
      if (date == null || minor == null || minor == 0) {
        bad++;
        continue;
      }
      final payee = RegExp(r'^P(.+)$', multiLine: true).firstMatch(r)?.group(1);
      final memo = RegExp(r'^M(.+)$', multiLine: true).firstMatch(r)?.group(1);
      rows.add(
        StatementRow(
          date: date,
          minor: minor,
          description: _tidy(payee ?? memo ?? ''),
          category:
              RegExp(r'^L(.+)$', multiLine: true).firstMatch(r)?.group(1) ?? '',
        ),
      );
    }
    return Statement(format: 'QIF', rows: rows, unreadable: bad);
  }
}

final class _Columns {
  const _Columns({
    required this.date,
    this.amount,
    this.debit,
    this.credit,
    this.payee,
    this.description,
    this.currency,
    this.category,
  });

  final int date;
  final int? amount;
  final int? debit;
  final int? credit;
  final int? payee;
  final int? description;
  final int? currency;
  final int? category;
}
