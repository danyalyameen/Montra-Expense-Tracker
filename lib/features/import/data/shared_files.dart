import 'dart:async';

import 'package:expense_tracker/features/import/domain/statement_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Statement files shared with Tilly from another app (Android).
abstract interface class SharedFiles {
  /// The file the app was opened with, or the latest one shared since.
  Future<StatementFile?> take();

  /// Fires when a file is shared while the app is open.
  Stream<void> get incoming;
}

final class NoSharedFiles implements SharedFiles {
  const NoSharedFiles();
  @override
  Future<StatementFile?> take() async => null;
  @override
  Stream<void> get incoming => const Stream.empty();
}

final class MethodChannelSharedFiles implements SharedFiles {
  MethodChannelSharedFiles() {
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') _incoming.add(null);
    });
  }

  static const MethodChannel _channel = MethodChannel('tilly/shared_file');
  final StreamController<void> _incoming = StreamController.broadcast();

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<StatementFile?> take() async {
    if (!_supported) return null;
    final m = await _channel.invokeMapMethod<String, Object?>('take');
    if (m == null) return null;
    return StatementFile(
      name: m['name']! as String,
      bytes: m['bytes']! as Uint8List,
    );
  }

  @override
  Stream<void> get incoming => _incoming.stream;
}
