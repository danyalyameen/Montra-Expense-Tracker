import 'package:equatable/equatable.dart';

final class CloudUser extends Equatable {
  const CloudUser({required this.id, this.email});

  final String id;
  final String? email;

  @override
  List<Object?> get props => [id, email];
}

/// Thrown for a sign-in step that did not work; [message] is for the user.
final class CloudAuthException implements Exception {
  const CloudAuthException(this.message);

  final String message;

  @override
  String toString() => 'CloudAuthException: $message';
}

/// Signing in for cloud sync, with a one-time code sent by email (no
/// password to remember or leak).
abstract interface class CloudAuth {
  /// False when this build has no cloud configured.
  bool get available;

  CloudUser? get currentUser;

  Stream<CloudUser?> get changes;

  Future<void> sendCode(String email);

  Future<void> verifyCode(String email, String code);

  Future<void> signOut();

  /// Deletes the account and everything stored in the cloud for it.
  Future<void> deleteAccount();
}

final class UnavailableCloudAuth implements CloudAuth {
  const UnavailableCloudAuth();

  @override
  bool get available => false;

  @override
  CloudUser? get currentUser => null;

  @override
  Stream<CloudUser?> get changes => const Stream.empty();

  static const _message = CloudAuthException(
    'Cloud sync is not set up in this build.',
  );

  @override
  Future<void> sendCode(String email) => Future.error(_message);

  @override
  Future<void> verifyCode(String email, String code) => Future.error(_message);

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() => Future.error(_message);
}
