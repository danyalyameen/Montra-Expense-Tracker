import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

/// Friends' pictures on the phone, one file per person and version
/// (`<user id>_<version>.jpg`), so a picture downloads once and opens
/// instantly afterwards, even offline.
///
/// A new version replaces the old file and drops it from memory, so a
/// changed picture shows at once. People who are no longer visible (they
/// hid their picture, or are no longer friends) are deleted.
final class AvatarCache {
  AvatarCache(
    Future<Directory> Function() dir, {
    Future<List<int>> Function(Uri url)? download,
  }) : _dir = dir,
       _download = download ?? _httpGet;

  /// Keeps nothing: pictures show as initials (widget tests).
  AvatarCache.none() : _dir = null, _download = _httpGet;

  /// In the app's private support folder (not backed up, not shared).
  factory AvatarCache.onDevice() => AvatarCache(() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/avatars');
  });

  final Future<Directory> Function()? _dir;
  final Future<List<int>> Function(Uri url) _download;
  Directory? _resolved;

  Future<Directory> _folder() async {
    final source = _dir;
    if (source == null) throw StateError('No picture folder');
    final dir = _resolved ??= await source();
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  static final RegExp _name = RegExp(r'^(.+)_(\d+)\.jpg$');

  File _file(Directory dir, String userId, int version) =>
      File('${dir.path}/${userId}_$version.jpg');

  /// The saved picture for this version, or null.
  Future<String?> cached(String userId, int version) async {
    if (_dir == null) return null;
    final file = _file(await _folder(), userId, version);
    return file.existsSync() ? file.path : null;
  }

  /// Saves [bytes] as the current picture and removes older versions.
  Future<String> save(String userId, int version, List<int> bytes) async {
    final dir = await _folder();
    final file = _file(dir, userId, version);
    final temp = File('${file.path}.part');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path); // never a half-written picture
    _evict(file.path);
    await _removeWhere(dir, (id, v) => id == userId && v != version);
    return file.path;
  }

  /// Downloads the picture from [url] (a short-lived signed link) and saves it.
  Future<String> fetch(String userId, int version, String url) async =>
      save(userId, version, await _download(Uri.parse(url)));

  /// Removes this person's pictures.
  Future<void> forget(String userId) async {
    if (_dir == null) return;
    await _removeWhere(await _folder(), (id, _) => id == userId);
  }

  /// Keeps only these people at these versions; everything else goes.
  Future<void> keepOnly(Map<String, int> current) async {
    if (_dir == null) return;
    await _removeWhere(await _folder(), (id, v) => current[id] != v);
  }

  Future<void> _removeWhere(
    Directory dir,
    bool Function(String userId, int version) remove,
  ) async {
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final match = _name.firstMatch(entity.uri.pathSegments.last);
      if (match == null) continue;
      if (remove(match.group(1)!, int.parse(match.group(2)!))) {
        _evict(entity.path);
        await entity.delete();
      }
    }
  }

  /// Drops a decoded picture from Flutter's memory cache.
  static void _evict(String path) {
    try {
      PaintingBinding.instance.imageCache.evict(FileImage(File(path)));
    } on Object {
      // No Flutter binding (plain Dart tests): nothing is cached in memory.
    }
  }

  static Future<List<int>> _httpGet(Uri url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(url);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Picture download failed', uri: url);
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > 2 * 1024 * 1024) {
          throw HttpException('Picture too large', uri: url);
        }
      }
      return bytes;
    } finally {
      client.close();
    }
  }
}
