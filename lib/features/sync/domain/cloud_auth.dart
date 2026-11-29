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
  const CloudAuthException(this.message, {this.unconfirmed = false});

  final String message;

  /// The account exists but its email is not confirmed yet; a new code
  /// has been sent.
  final bool unconfirmed;

  @override
  String toString() => 'CloudAuthException: $message';
}

/// Signing in for cloud sync with an email and a password. A new account
/// confirms its email with a 6-digit code from that email; a forgotten
/// password is reset the same way.
abstract interface class CloudAuth {
  /// False when this build has no cloud configured.
  bool get available;

  CloudUser? get currentUser;

  Stream<CloudUser?> get changes;

  Future<void> signIn(String email, String password);

  /// Creates the account and emails a code to confirm it. Returns true when
  /// the account is signed in straight away (no confirmation needed).
  Future<bool> signUp(String email, String password);

  Future<void> confirmSignUp(String email, String code);

  Future<void> resendConfirmation(String email);

  /// Emails a code for setting a new password.
  Future<void> sendPasswordReset(String email);

  /// Sets [newPassword] with the code from [sendPasswordReset], and signs in.
  Future<void> resetPassword(String email, String code, String newPassword);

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
  Future<void> signIn(String email, String password) => Future.error(_message);

  @override
  Future<bool> signUp(String email, String password) => Future.error(_message);

  @override
  Future<void> confirmSignUp(String email, String code) =>
      Future.error(_message);

  @override
  Future<void> resendConfirmation(String email) => Future.error(_message);

  @override
  Future<void> sendPasswordReset(String email) => Future.error(_message);

  @override
  Future<void> resetPassword(String email, String code, String newPassword) =>
      Future.error(_message);

  @override
  Future<void> signOut() async {}

  @override
  Future<void> deleteAccount() => Future.error(_message);
}
