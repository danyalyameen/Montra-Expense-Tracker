import 'package:local_auth/local_auth.dart';

/// The phone's own lock: fingerprint, face, or its PIN, pattern or
/// password as a fallback.
abstract interface class DeviceAuth {
  /// Whether the phone has any screen lock this app can ask for.
  Future<bool> isAvailable();

  /// Asks the user to confirm it is them. `false` if they cancel or fail.
  Future<bool> authenticate(String reason);
}

final class LocalDeviceAuth implements DeviceAuth {
  const LocalDeviceAuth();

  static final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      // No enrolled lock, too many attempts, or the prompt was dismissed.
      return false;
    }
  }
}
