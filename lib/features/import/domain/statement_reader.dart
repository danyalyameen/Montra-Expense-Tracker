import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/import/domain/pdf_statement_parser.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:xml/xml.dart';

/// A file the user picked or shared with Tilly.
final class StatementFile {
  const StatementFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// The file is locked: ask for its password ([wrong]: the one given was not
/// right).
final class PasswordRequired implements Exception {
  const PasswordRequired({this.wrong = false});
  final bool wrong;
}

/// Reads the text of each page of a PDF; throws [PasswordRequired].
abstract interface class PdfTextReader {
  Future<List<String>> pages(Uint8List bytes, {String? password});
}

/// Opens any statement file: CSV, OFX/QFX, QIF, XLSX, PDF, or a ZIP holding
/// one of them, with a password when the PDF or ZIP has one.
final class StatementReader {
  const StatementReader(this._pdf);

  final PdfTextReader _pdf;

  static const List<String> extensions = [
    'csv', 'ofx', 'qfx', 'qif', 'txt', 'xlsx', 'pdf', 'zip', //
  ];

  Future<Statement> read(
    StatementFile file,
    Currency currency, {
    String? password,
  }) async {
    final b = file.bytes;
    if (_starts(b, [0x25, 0x50, 0x44, 0x46])) {
      final pages = await _pdf.pages(b, password: password);
      return PdfStatementParser.parse(pages, currency);
    }
    if (_starts(b, [0xD0, 0xCF, 0x11, 0xE0])) {
      throw const StatementFormatException(
        'This is a password-protected or older Excel file, which cannot be '
        'opened here. In Excel, save it as CSV and import that.',
      );
    }
    if (_starts(b, [0x50, 0x4B, 0x03, 0x04])) {
      return _zip(b, currency, password);
    }
    return StatementParser.parse(decodeText(b), currency);
  }

  static bool _starts(Uint8List b, List<int> magic) {
    if (b.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (b[i] != magic[i]) return false;
    }
    return true;
  }

  /// UTF-8, or Latin-1 for older European bank exports.
  static String decodeText(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  Future<Statement> _zip(
    Uint8List bytes,
    Currency currency,
    String? password,
  ) async {
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, password: password);
    } on Object {
      throw PasswordRequired(wrong: password != null);
    }
    if (archive.findFile('xl/workbook.xml') != null) {
      return StatementParser.parse(_xlsxToCsv(archive), currency);
    }
    for (final f in archive.files) {
      if (!f.isFile) continue;
      final ext = f.name.split('.').last.toLowerCase();
      if (!extensions.contains(ext) || ext == 'zip') continue;
      Uint8List? content;
      try {
        content = f.readBytes();
      } on Object {
        content = null;
      }
      // An encrypted entry without (the right) password reads as nothing.
      if (content == null || content.isEmpty) {
        throw PasswordRequired(wrong: password != null);
      }
      return read(
        StatementFile(name: f.name, bytes: content),
        currency,
        password: password,
      );
    }
    throw const StatementFormatException(
      'The ZIP file has no statement in it (CSV, OFX, QIF, XLSX or PDF).',
    );
  }

  /// The first sheet of a workbook as CSV text.
  static String _xlsxToCsv(Archive archive) {
    String text(String name) {
      final f = archive.findFile(name);
      return f == null ? '' : utf8.decode(f.readBytes() ?? Uint8List(0));
    }

    final shared = <String>[];
    final sst = text('xl/sharedStrings.xml');
    if (sst.isNotEmpty) {
      for (final si in XmlDocument.parse(sst).findAllElements('si')) {
        shared.add(si.findAllElements('t').map((t) => t.innerText).join());
      }
    }
    final sheetName = archive.files
        .map((f) => f.name)
        .where((n) => n.startsWith('xl/worksheets/sheet'))
        .fold<String?>(null, (a, b) => a == null || b.compareTo(a) < 0 ? b : a);
    if (sheetName == null) {
      throw const StatementFormatException('The workbook has no sheets.');
    }
    final dateStyles = _dateStyles(text('xl/styles.xml'));
    final out = StringBuffer();
    for (final row in XmlDocument.parse(
      text(sheetName),
    ).findAllElements('row')) {
      final cells = <int, String>{};
      for (final c in row.findElements('c')) {
        final ref = c.getAttribute('r') ?? '';
        final col = _column(ref);
        final type = c.getAttribute('t');
        final v =
            c.getElement('v')?.innerText ??
            c.findAllElements('t').map((t) => t.innerText).join();
        String value;
        if (type == 's') {
          value = shared[int.tryParse(v) ?? 0];
        } else if (type == null &&
            dateStyles.contains(int.tryParse(c.getAttribute('s') ?? '')) &&
            double.tryParse(v) != null) {
          value = _excelDate(double.parse(v));
        } else {
          value = v;
        }
        cells[col] = value;
      }
      if (cells.isEmpty) continue;
      final last = cells.keys.reduce((a, b) => a > b ? a : b);
      out.writeln(
        [
          for (var i = 0; i <= last; i++)
            '"${(cells[i] ?? '').replaceAll('"', '""')}"',
        ].join(','),
      );
    }
    return out.toString();
  }

  static int _column(String ref) {
    var n = 0;
    for (final ch in ref.codeUnits) {
      if (ch < 65 || ch > 90) break;
      n = n * 26 + (ch - 64);
    }
    return n - 1;
  }

  /// The cell style indexes that format a number as a date: built-in
  /// formats 14–22 and 45–47, or a custom format with day/month/year parts.
  static Set<int> _dateStyles(String stylesXml) {
    if (stylesXml.isEmpty) return {};
    final doc = XmlDocument.parse(stylesXml);
    final custom = <int>{};
    for (final f in doc.findAllElements('numFmt')) {
      final id = int.tryParse(f.getAttribute('numFmtId') ?? '');
      final code = (f.getAttribute('formatCode') ?? '')
          .toLowerCase()
          .replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]'), '');
      if (id != null && RegExp('[dy]').hasMatch(code) && code.contains('m')) {
        custom.add(id);
      }
    }
    bool isDate(int id) =>
        (id >= 14 && id <= 22) || (id >= 45 && id <= 47) || custom.contains(id);
    final xfs = doc.findAllElements('cellXfs').firstOrNull;
    final out = <int>{};
    if (xfs == null) return out;
    var i = 0;
    for (final xf in xfs.findElements('xf')) {
      if (isDate(int.tryParse(xf.getAttribute('numFmtId') ?? '') ?? 0)) {
        out.add(i);
      }
      i++;
    }
    return out;
  }

  static String _excelDate(double serial) {
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: serial.round()));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }
}
