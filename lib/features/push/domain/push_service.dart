/// A friend notification that arrived while the app was open.
final class PushMessage {
  const PushMessage({
    required this.title,
    required this.body,
    required this.route,
  });

  final String title;
  final String body;

  /// The screen it is about, e.g. `/friends/bill/<id>`.
  final String route;
}

/// Push notifications from Tilly's server (friend requests, shared bills,
/// the wheel, challenges). The server decides who hears what; the app only
/// registers where to deliver them and reacts when they arrive.
abstract interface class PushService {
  /// False in builds without Firebase set up: nothing is registered.
  bool get available;

  /// This phone's delivery address, or null if it cannot get one.
  Future<String?> token();

  /// A new address replaced the old one.
  Stream<String> get tokenRefresh;

  /// Messages that arrive while the app is open (the system shows the
  /// others itself).
  Stream<PushMessage> get messages;

  /// Routes of notifications the user tapped while the app was running.
  Stream<String> get taps;

  /// The route of the notification that started the app, if any.
  Future<String?> launchRoute();

  /// Stops delivery to this phone (on sign-out).
  Future<void> forget();
}

/// No push: builds without Firebase, and tests.
final class NoPush implements PushService {
  const NoPush();

  @override
  bool get available => false;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRefresh => const Stream.empty();

  @override
  Stream<PushMessage> get messages => const Stream.empty();

  @override
  Stream<String> get taps => const Stream.empty();

  @override
  Future<String?> launchRoute() async => null;

  @override
  Future<void> forget() async {}
}

/// Only screens inside the app can be opened from a notification.
bool isSafeRoute(String? route) =>
    route != null &&
    RegExp(r'^/friends(/bill/[0-9a-f-]{36})?$').hasMatch(route);
