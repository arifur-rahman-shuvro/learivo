import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// "Prove it is you" with the phone's own fingerprint, face or screen lock, behind a small interface.
abstract class DeviceAuth {
  /// False when the phone has no screen lock or biometrics set up.
  Future<bool> isSupported();

  /// True when the student passed. Falls back to the phone PIN, pattern or password.
  Future<bool> authenticate(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      // Cancelled, too many tries, or no lock set: all mean "not unlocked".
      return false;
    }
  }
}

final deviceAuthProvider = Provider<DeviceAuth>((ref) => LocalDeviceAuth());
