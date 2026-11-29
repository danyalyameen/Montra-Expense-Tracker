import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/autotrack/domain/bank_lexicon.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';

/// Reads transactions out of the text of a PDF bank statement.
///
/// PDF statements have no fixed columns, so this looks for lines that
/// start with a date and end with amounts: "05 Nov  TESCO STORES  23.40
/// 1,204.10". With a running balance, whether a line is money in or out
/// comes from how the balance moved; otherwise from CR/DR, the sign, or
/// words like "salary" or "refund". The preview lets the user check.
abstract final class PdfStatementParser {
  static final RegExp _dateStart = RegExp(
    r'^\s*(\d{4}-\d{1,2}-\d{1,2}|\d{1,2}[./-]\d{1,2}(?:[./-]\d{2,4})?|'
    r'\d{1,2}\.?\s+[A-Za-zÀ-ÿ]{3,5}\.?(?:\s+\d{2,4})?|'
    r'[A-Za-z]{3,9}\.?\s+\d{1,2}(?:,?\s+\d{4})?)\b',
    unicode: true,
  );

  // 1,234.56 / 1.234,56 / 1 234,56 / -12.50 / (12.50) / 12.50 CR, with an
  // optional currency sign.
  static final RegExp _amount = RegExp(
    r'(?<![\w.,])[-−(]?\s?[£€$]?\s?\d{1,3}(?:[,.\s]\d{3})*[.,]\d{2}\)?'
    r'(?:\s?(?:CR|DR|Cr|Dr|-))?(?![\d])',
  );

  static final RegExp _opening = RegExp(
    r'brought forward|opening balance|previous balance|balance b/?f|'
    r'start(ing)? balance|saldo anterior|alter kontostand|ancien solde|'
    r'saldo iniziale|beginsaldo|saldo początkowe',
    caseSensitive: false,
  );

  static final RegExp _skip = RegExp(
    r'carried forward|closing balance|total|summe|totaal|totale|razem|'
    r'page \d|seite \d',
    caseSensitive: false,
  );

  static final RegExp _creditWords = RegExp(
    '(?<![\\p{L}])(?:${BankLexicon.credit.map(RegExp.escape).join('|')})'
    '(?![\\p{L}])',
    unicode: true,
    caseSensitive: false,
  );

  static Statement parse(
    List<String> pages,
    Currency currency, {
    DateTime? now,
  }) {
    final lines = [
      for (final p in pages)
        for (final l in p.split(RegExp(r'\r\n|\n|\r')))
          if (l.trim().isNotEmpty) l.trim(),
    ];
    final year = _likelyYear(lines.join(' '), now ?? DateTime.now());
    final dayFirst = StatementParser.dayFirst([
      for (final l in lines) _dateStart.firstMatch(l)?.group(1) ?? '',
    ], currency);

    final rows = <StatementRow>[];
    int? balance;
    var bad = 0;
    DateTime? lastDate;
    for (final line in lines) {
      final amounts = _amount.allMatches(line).toList();
      if (_opening.hasMatch(line)) {
        if (amounts.isNotEmpty) {
          balance = StatementParser.parseMoney(
            amounts.last.group(0)!,
            currency,
          );
        }
        continue;
      }
      if (_skip.hasMatch(line)) continue;
      final dm = _dateStart.firstMatch(line);
      if (dm == null || amounts.isEmpty) continue;
      var date =
          StatementParser.parseDate(dm.group(1)!, dayFirst: dayFirst) ??
          StatementParser.parseDate(
            '${dm.group(1)!} $year',
            dayFirst: dayFirst,
          ) ??
          StatementParser.parseDate(
            '${dm.group(1)!}/$year'.replaceAll(' /', '/'),
            dayFirst: dayFirst,
          );
      if (date == null) {
        bad++;
        continue;
      }
      // A statement over New Year: "28 Dec ... 02 Jan" moves to next year.
      if (lastDate != null &&
          date.isBefore(lastDate.subtract(const Duration(days: 200)))) {
        date = DateTime(date.year + 1, date.month, date.day, date.hour);
      }
      lastDate = date;

      final first = amounts.first;
      final description = line
          .substring(dm.end, first.start)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final amountText = amounts.length >= 2
          ? amounts[amounts.length - 2].group(0)!
          : first.group(0)!;
      final raw = StatementParser.parseMoney(amountText, currency);
      if (raw == null || raw == 0) {
        bad++;
        continue;
      }
      int signed;
      final newBalance = amounts.length >= 2
          ? StatementParser.parseMoney(amounts.last.group(0)!, currency)
          : null;
      if (balance != null && newBalance != null) {
        // The balance tells which way the money went.
        signed = newBalance - balance >= 0 ? raw.abs() : -raw.abs();
      } else if (raw < 0 || RegExp(r'DR|Dr').hasMatch(amountText)) {
        signed = -raw.abs();
      } else if (RegExp(r'CR|Cr').hasMatch(amountText) ||
          _creditWords.hasMatch(description)) {
        signed = raw.abs();
      } else {
        signed = -raw.abs();
      }
      if (newBalance != null) balance = newBalance;
      rows.add(
        StatementRow(date: date, minor: signed, description: description),
      );
    }
    if (rows.isEmpty) {
      throw const StatementFormatException(
        'No transactions were found in this PDF. If your bank offers it, '
        'download the statement as CSV instead.',
      );
    }
    return Statement(format: 'PDF', rows: rows, unreadable: bad);
  }

  /// The most common year in the text, for dates written without one.
  static int _likelyYear(String text, DateTime now) {
    final counts = <int, int>{};
    for (final m in RegExp(r'\b(19[9]\d|20\d\d)\b').allMatches(text)) {
      final y = int.parse(m.group(1)!);
      if (y > now.year) continue;
      counts[y] = (counts[y] ?? 0) + 1;
    }
    if (counts.isEmpty) return now.year;
    return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }
}
