import 'package:expense_tracker/features/ledger/domain/ledger_models.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_cubit.dart';
import 'package:expense_tracker/features/ledger/presentation/ledger_ui.dart';
import 'package:intl/intl.dart';

/// Which transactions to export.
enum ExportRange {
  thisMonth('This month'),
  last3Months('Last 3 months'),
  thisYear('This year'),
  allTime('All time');

  const ExportRange(this.label);

  final String label;

  bool includes(DateTime at, DateTime now) => switch (this) {
    thisMonth => at.year == now.year && at.month == now.month,
    last3Months => !at.isBefore(DateTime(now.year, now.month - 2)),
    thisYear => at.year == now.year,
    allTime => true,
  };
}

List<LedgerTransaction> transactionsIn(
  LedgerState ledger,
  ExportRange range,
  DateTime now,
) => [
  for (final t in ledger.transactions)
    if (range.includes(t.occurredAt, now)) t,
]..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

/// A spreadsheet of [transactions], oldest first, that opens cleanly in
/// Excel, Google Sheets and Numbers (RFC 4180 quoting, CRLF line ends and
/// a byte order mark so non-English descriptions survive Excel).
///
/// Amounts are signed: income positive, expenses negative, transfers as
/// moved. Text that a spreadsheet would run as a formula is neutralised
/// (OWASP "CSV injection"), since descriptions are free text.
String transactionsCsv(
  LedgerState ledger,
  List<LedgerTransaction> transactions,
) {
  final date = DateFormat('yyyy-MM-dd HH:mm');
  final rows = <List<String>>[
    const [
      'Date',
      'Type',
      'Category',
      'Subcategory',
      'Wallet',
      'To wallet',
      'Amount',
      'Currency',
      'Description',
    ],
    for (final t in transactions)
      [
        date.format(t.occurredAt),
        t.type.label,
        _text(ledger.mainCategoryOf(t.categoryId)?.name ?? ''),
        _text(
          ledger.categoryById(t.categoryId)?.isSubcategory ?? false
              ? ledger.categoryById(t.categoryId)!.name
              : '',
        ),
        _text(ledger.walletById(t.walletId)?.name ?? ''),
        _text(ledger.walletById(t.toWalletId)?.name ?? ''),
        (t.type == TransactionType.expense ? -t.amount : t.amount)
            .toInputString(),
        t.amount.currency.code,
        _text(t.note),
      ],
  ];
  return '﻿${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';
}

const _formulaStarts = ['=', '+', '-', '@', '\t', '\r'];

/// Free text that starts like a formula gets a leading apostrophe, which
/// spreadsheets show as plain text.
String _text(String value) =>
    _formulaStarts.any(value.startsWith) ? "'$value" : value;

String _cell(String value) => value.contains(RegExp('[",\r\n]'))
    ? '"${value.replaceAll('"', '""')}"'
    : value;

/// "transactions-2026-11-29.csv"
String exportFileName(DateTime now) =>
    'transactions-${DateFormat('yyyy-MM-dd').format(now)}.csv';
