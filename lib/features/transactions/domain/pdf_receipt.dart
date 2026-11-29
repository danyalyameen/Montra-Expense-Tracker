import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// One rendered page: BGRA pixels.
typedef PageBitmap = ({int width, int height, Uint8List bgra});

/// Joins rendered pages top to bottom into one JPEG, so a PDF receipt is
/// kept, shown and synced like a photo, and never needs its password again.
Uint8List pagesToJpeg(List<PageBitmap> pages, {int quality = 80}) {
  if (pages.isEmpty) throw ArgumentError('no pages');
  final width = pages.map((p) => p.width).reduce((a, b) => a > b ? a : b);
  final height = pages.fold(0, (sum, p) => sum + p.height);
  final out = img.Image(width: width, height: height);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  var y = 0;
  for (final p in pages) {
    final page = img.Image.fromBytes(
      width: p.width,
      height: p.height,
      bytes: p.bgra.buffer,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    );
    img.compositeImage(out, page, dstY: y);
    y += p.height;
  }
  return Uint8List.fromList(img.encodeJpg(out, quality: quality));
}

/// The first pages of a PDF, rendered. Throws PasswordRequired when it is
/// locked and [password] is missing or wrong.
abstract interface class PdfPageRenderer {
  Future<List<PageBitmap>> render(
    Uint8List pdf, {
    String? password,
    int maxPages = 3,
    int width = 1200,
  });
}
