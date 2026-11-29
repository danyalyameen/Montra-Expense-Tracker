import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:expense_tracker/core/money/currency.dart';
import 'package:expense_tracker/features/import/domain/pdf_statement_parser.dart';
import 'package:expense_tracker/features/import/domain/statement_parser.dart';
import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pretends to be PDFium: the PDF needs [password] when one is set.
final class FakePdf implements PdfTextReader {
  FakePdf(this.text, {this.password});
  final String text;
  final String? password;

  @override
  Future<List<String>> pages(Uint8List bytes, {String? password}) async {
    if (this.password != null && password != this.password) {
      throw PasswordRequired(wrong: password != null);
    }
    return [text];
  }
}

Uint8List pdfBytes() => Uint8List.fromList(utf8.encode('%PDF-1.7 ...'));

const csv = 'Date,Description,Amount\n2026-11-05,Tesco,-23.40\n';

void main() {
  group('PDF statements', () {
    test('a running balance tells money in from money out', () {
      final s = PdfStatementParser.parse(
        [
          '''
Barclays Bank UK PLC   Statement 1 Nov 2026 - 30 Nov 2026
Date  Description  Money out  Money in  Balance
01 Nov  Balance brought forward  1,000.00
03 Nov  TESCO STORES 2041  23.40  976.60
05 Nov  ACME LTD  2,400.00  3,376.60
07 Nov  NETFLIX.COM  10.99  3,365.61
Page 1 of 2
''',
        ],
        Currency.gbp,
        now: DateTime(2026, 12, 2),
      );
      expect(s.format, 'PDF');
      expect(s.rows.map((r) => r.minor), [-2340, 240000, -1099]);
      expect(s.rows.first.date, DateTime(2026, 11, 3, 12));
      expect(s.rows.first.description, 'TESCO STORES 2041');
    });

    test('without a balance: DR/CR, signs and income words', () {
      final s = PdfStatementParser.parse(
        [
          '''
11/05/2026 STARBUCKS 5.75
11/06/2026 PAYROLL ACME 1,500.00 CR
11/07/2026 AMAZON -42.10
11/08/2026 Refund from Zara 19.99
''',
        ],
        Currency.usd,
        now: DateTime(2026, 12, 2),
      );
      expect(s.rows.map((r) => r.minor), [-575, 150000, -4210, 1999]);
      expect(s.rows.first.date.day, 5);
    });

    test('a PDF with nothing to read says so', () {
      expect(
        () => PdfStatementParser.parse(['Thank you for banking'], Currency.gbp),
        throwsA(isA<StatementFormatException>()),
      );
    });
  });

  group('password-protected files', () {
    test('a locked PDF asks for the password, then opens', () async {
      final reader = StatementReader(
        FakePdf('03 Nov 2026 TESCO 23.40', password: '1234'),
      );
      final file = StatementFile(name: 'statement.pdf', bytes: pdfBytes());
      await expectLater(
        reader.read(file, Currency.gbp),
        throwsA(isA<PasswordRequired>().having((e) => e.wrong, 'wrong', false)),
      );
      await expectLater(
        reader.read(file, Currency.gbp, password: 'nope'),
        throwsA(isA<PasswordRequired>().having((e) => e.wrong, 'wrong', true)),
      );
      final s = await reader.read(file, Currency.gbp, password: '1234');
      expect(s.rows.single.minor, -2340);
    });

    test('a password-protected ZIP with a CSV inside', () async {
      final archive = Archive()
        ..add(ArchiveFile.bytes('statement.csv', utf8.encode(csv)));
      final zip = Uint8List.fromList(
        ZipEncoder(password: 'secret').encode(archive),
      );
      final reader = StatementReader(FakePdf(''));
      final file = StatementFile(name: 'statement.zip', bytes: zip);
      await expectLater(
        reader.read(file, Currency.gbp),
        throwsA(isA<PasswordRequired>()),
      );
      final s = await reader.read(file, Currency.gbp, password: 'secret');
      expect(s.rows.single.minor, -2340);
    });

    test('an encrypted Excel file explains what to do', () async {
      final ole = Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0]);
      await expectLater(
        const StatementReader(_NoPdf())
            .read(StatementFile(name: 'x.xlsx', bytes: ole), Currency.gbp),
        throwsA(isA<StatementFormatException>()),
      );
    });
  });

  test('an XLSX sheet with dates and amounts', () async {
    final archive = Archive()
      ..add(ArchiveFile.string('xl/workbook.xml', '<workbook/>'))
      ..add(
        ArchiveFile.string(
          'xl/sharedStrings.xml',
          '<sst><si><t>Date</t></si><si><t>Description</t></si>'
              '<si><t>Amount</t></si><si><t>Tesco</t></si></sst>',
        ),
      )
      ..add(
        ArchiveFile.string(
          'xl/styles.xml',
          '<styleSheet><cellXfs><xf numFmtId="0"/><xf numFmtId="14"/>'
              '<xf numFmtId="4"/></cellXfs></styleSheet>',
        ),
      )
      ..add(
        ArchiveFile.string(
          'xl/worksheets/sheet1.xml',
          '<worksheet><sheetData>'
              '<row><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c>'
              '<c r="C1" t="s"><v>2</v></c></row>'
              // 46331 is 5 Nov 2026; 45000 in a number style is an amount.
              '<row><c r="A2" s="1"><v>46331</v></c><c r="B2" t="s"><v>3</v></c>'
              '<c r="C2" s="2"><v>-45000</v></c></row>'
              '</sheetData></worksheet>',
        ),
      );
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final s = await const StatementReader(_NoPdf())
        .read(StatementFile(name: 'x.xlsx', bytes: bytes), Currency.gbp);
    expect(s.rows.single.date, DateTime(2026, 11, 5, 12));
    expect(s.rows.single.minor, -4500000);
    expect(s.rows.single.description, 'Tesco');
  });

  test('Latin-1 text files are read', () async {
    final bytes = Uint8List.fromList(
      latin1.encode('Datum;Empfänger;Betrag\n03.11.2026;Bäckerei;-3,20\n'),
    );
    final s = await const StatementReader(_NoPdf())
        .read(StatementFile(name: 'x.csv', bytes: bytes), Currency.eur);
    expect(s.rows.single.description, 'Bäckerei');
  });
}

final class _NoPdf implements PdfTextReader {
  const _NoPdf();
  @override
  Future<List<String>> pages(Uint8List bytes, {String? password}) async => [];
}
