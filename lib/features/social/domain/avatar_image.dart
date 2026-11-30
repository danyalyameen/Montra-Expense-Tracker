import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A picked photo as a 512×512 JPEG, cropped to the centre: small enough
/// to load fast, and the only format the avatars bucket accepts.
Uint8List avatarJpeg(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Not an image');
  final upright = img.bakeOrientation(decoded);
  final side = upright.width < upright.height ? upright.width : upright.height;
  final square = img.copyCrop(
    upright,
    x: (upright.width - side) ~/ 2,
    y: (upright.height - side) ~/ 2,
    width: side,
    height: side,
  );
  final small = side > 512 ? img.copyResize(square, width: 512) : square;
  return Uint8List.fromList(img.encodeJpg(small, quality: 85));
}
