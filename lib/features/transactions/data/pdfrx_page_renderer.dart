import 'dart:typed_data';

import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:expense_tracker/features/transactions/domain/pdf_receipt.dart';
import 'package:pdfrx/pdfrx.dart';

final class PdfrxPageRenderer implements PdfPageRenderer {
  const PdfrxPageRenderer();

  @override
  Future<List<PageBitmap>> render(
    Uint8List pdf, {
    String? password,
    int maxPages = 3,
    int width = 1200,
  }) async {
    await pdfrxFlutterInitialize();
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openData(
        pdf,
        passwordProvider: createSimplePasswordProvider(password),
      );
    } on PdfPasswordException {
      throw PasswordRequired(wrong: password != null);
    }
    try {
      final out = <PageBitmap>[];
      for (final page in doc.pages.take(maxPages)) {
        final h = (page.height * width / page.width).round();
        final image = await page.render(
          fullWidth: width.toDouble(),
          fullHeight: h.toDouble(),
          backgroundColor: 0xFFFFFFFF,
        );
        if (image == null) continue;
        out.add((
          width: image.width,
          height: image.height,
          bgra: Uint8List.fromList(image.pixels),
        ));
        image.dispose();
      }
      return out;
    } finally {
      await doc.dispose();
    }
  }
}
