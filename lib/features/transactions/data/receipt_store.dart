import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

enum ReceiptSource { camera, gallery }

/// Receipt photos: taken or picked, then kept in the app's own folder so
/// they stay when the original is deleted from the gallery.
abstract interface class ReceiptStore {
  /// A temporary path to the photo, or `null` if the user cancels.
  Future<String?> pick(ReceiptSource source);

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
