import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

enum ReceiptSource { camera, gallery, file }

/// Receipt photos: taken or picked, then kept in the app's own folder so
/// they stay when the original is deleted from the gallery.
abstract interface class ReceiptStore {
  /// A temporary path to the photo, or `null` if the user cancels. For
  /// [ReceiptSource.file] it may be a PDF; see [isPdf].
  Future<String?> pick(ReceiptSource source);

  /// Writes [jpeg] (a rendered PDF receipt) to a temporary file.
  Future<String> saveTemp(Uint8List jpeg);

  /// Copies [tempPath] into the app's receipts folder as the receipt of
  /// transaction [id] and returns where it now lives.
  Future<String> keep(String tempPath, String id);

  /// Deletes a kept receipt. Missing files are fine.
  Future<void> remove(String path);
}

final class DeviceReceiptStore implements ReceiptStore {
  const DeviceReceiptStore();

  @override
  Future<String?> pick(ReceiptSource source) async {
    if (source == ReceiptSource.file) {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'heic', 'webp'],
      );
      return file?.path;
    }
    final photo = await ImagePicker().pickImage(
      source: source == ReceiptSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Enough to read a receipt, small enough to keep many.
      maxWidth: 1600,
      imageQuality: 75,
      requestFullMetadata: false,
    );
    return photo?.path;
  }

  @override
  Future<String> saveTemp(Uint8List jpeg) async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/receipt-${DateTime.now().microsecondsSinceEpoch}.jpg';
    await File(path).writeAsBytes(jpeg, flush: true);
    return path;
  }

  @override
  Future<String> keep(String tempPath, String id) async {
    final dir = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/receipts',
    );
    await dir.create(recursive: true);
    // A new name each time, so an image cache never shows an old photo.
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = '${dir.path}/$id-$stamp.jpg';
    await File(tempPath).copy(target);
    return target;
  }

  @override
  Future<void> remove(String path) async {
    final file = File(path);
    if (file.existsSync()) await file.delete();
  }
}

/// Whether [path] is a PDF (by its first bytes, not its name).
Future<bool> isPdf(String path) async {
  try {
    final head = await File(path).openRead(0, 4).first;
    return head.length == 4 &&
        head[0] == 0x25 &&
        head[1] == 0x50 &&
        head[2] == 0x44 &&
        head[3] == 0x46;
  } on Object {
    return false;
  }
}
