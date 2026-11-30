import 'dart:async';

import 'package:expense_tracker/features/push/domain/push_service.dart';

/// Push without Firebase: tests hand it tokens, messages and taps.
final class FakePush implements PushService {
  FakePush({this.currentToken = 'token-0000000000000000001', this.launch});

  String? currentToken;
  String? launch;
  int forgotten = 0;

  // ignore: close_sinks, lives as long as the test.
  final StreamController<String> refreshes = StreamController.broadcast();
  // ignore: close_sinks, lives as long as the test.
  final StreamController<PushMessage> arriving = StreamController.broadcast();
  // ignore: close_sinks, lives as long as the test.
  final StreamController<String> tapped = StreamController.broadcast();

  @override
  bool get available => true;

  @override
  Future<String?> token() async => currentToken;

  @override
  Stream<String> get tokenRefresh => refreshes.stream;

  @override
  Stream<PushMessage> get messages => arriving.stream;

  @override
  Stream<String> get taps => tapped.stream;

  @override
  Future<String?> launchRoute() async => launch;

  @override
  Future<void> forget() async {
    forgotten++;
    currentToken = null;
  }
}
