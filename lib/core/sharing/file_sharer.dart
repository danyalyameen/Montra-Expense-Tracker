import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a generated file to the system share sheet, so the user can save
/// it, email it or open it in another app, and opens a file the user picks.
abstract interface class FileSharer {
  /// Lets the user pick a file with one of [extensions] and returns its
  /// text, or `null` if they cancel.
  Future<String?> pickText({required List<String> extensions});

  /// Like [pickText], but the raw bytes and the file's name.
  Future<({String name, Uint8List bytes})?> pickFile({
    required List<String> extensions,
  });

  /// [origin] is where the share popover points on iPad.
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    Rect? origin,
  });
}

class SharePlusFileSharer implements FileSharer {
  const SharePlusFileSharer();

  @override
  Future<String?> pickText({required List<String> extensions}) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    try {
      return utf8.decode(bytes);
    } on FormatException {
      // Older European bank exports are often Latin-1 / Windows-1252.
      return latin1.decode(bytes);
    }
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    required List<String> extensions,
  }) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    return (name: file.name, bytes: await file.readAsBytes());
  }

  @override
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(content),
            mimeType: mimeType,
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
        sharePositionOrigin: origin,
      ),
    );
  }
}
