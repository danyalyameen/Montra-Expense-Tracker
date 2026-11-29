import 'dart:typed_data';

import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:pdfrx/pdfrx.dart';

/// Reads PDF text with PDFium, on the phone.
final class PdfrxTextReader implements PdfTextReader {
  const PdfrxTextReader();

  @override
  Future<List<String>> pages(Uint8List bytes, {String? password}) async {
    await pdfrxFlutterInitialize();
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openData(
        bytes,
        passwordProvider: createSimplePasswordProvider(password),
      );
    } on PdfPasswordException {
      throw PasswordRequired(wrong: password != null);
    }
    try {
      return [
        for (final page in doc.pages) (await page.loadText())?.fullText ?? '',
      ];
    } finally {
      await doc.dispose();
    }
  }
}
