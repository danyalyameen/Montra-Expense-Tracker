import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/features/transactions/data/receipt_store.dart';
import 'package:expense_tracker/features/transactions/domain/pdf_receipt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

PageBitmap page(int w, int h, int blue) {
  final bgra = Uint8List(w * h * 4);
  for (var i = 0; i < bgra.length; i += 4) {
    bgra[i] = blue; // B
    bgra[i + 3] = 255; // A
  }
  return (width: w, height: h, bgra: bgra);
}

void main() {
  test('pages are stacked into one JPEG', () {
    final jpeg = pagesToJpeg([page(100, 50, 200), page(80, 30, 10)]);
    final decoded = img.decodeJpg(jpeg)!;
    expect(decoded.width, 100);
    expect(decoded.height, 80);
    // The first page is blue.
    expect(decoded.getPixel(10, 10).b, greaterThan(150));
  });

  test('PDFs are recognised by their bytes, not their name', () async {
    final dir = await Directory.systemTemp.createTemp('receipt');
    final pdf = File('${dir.path}/a.jpg')..writeAsStringSync('%PDF-1.7');
    final jpg = File('${dir.path}/b.pdf')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);
    expect(await isPdf(pdf.path), isTrue);
    expect(await isPdf(jpg.path), isFalse);
    expect(await isPdf('${dir.path}/missing'), isFalse);
    await dir.delete(recursive: true);
  });
}
