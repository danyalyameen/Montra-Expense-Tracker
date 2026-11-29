import 'dart:convert';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// Hands a generated file to the system share sheet, so the user can save
/// it, email it or open it in another app.
abstract interface class FileSharer {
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
